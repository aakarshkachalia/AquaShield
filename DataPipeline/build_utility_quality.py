"""
Builds AquaShield/AquaShield/UtilityQuality.json: what is publicly known about each North Carolina community
water system, bundled into the app so the lookup is instant, offline and sends nothing anywhere.

Sources (all public, U.S. EPA unless noted):
  - SDWIS Water System table (name, population, source water, utility phone)  data.epa.gov/efservice
  - SDWIS Lead and Copper Rule 90th-percentile results (LCR_SAMPLE + LCR_SAMPLE_RESULT)
  - SDWIS health-based violations since 2016
  - UCMR 5 occurrence data (29 PFAS + lithium, sampled 2023-2025), and its PWSID-to-ZIP table
  - DataPipeline/curated_ccr.json: values copied by hand from a utility's own Consumer Confidence Report

EWG's Tap Water Database is NOT used: EWG offers no public API and its terms limit the data to personal use.
The app links to EWG instead.

Usage:
  1. Download and unzip https://www.epa.gov/system/files/other-files/2023-08/ucmr5-occurrence-data-by-state.zip
  2. python DataPipeline/build_utility_quality.py --ucmr5-dir /path/to/unzipped
"""

import argparse
import csv
import glob
import json
import os
import sys
import time
import urllib.request
from collections import defaultdict
from datetime import date, datetime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "AquaShield", "AquaShield", "UtilityQuality.json")
CURATED = os.path.join(ROOT, "DataPipeline", "curated_ccr.json")
EF = "https://data.epa.gov/efservice"
VIOLATIONS_SINCE = "2016-01-01"

# SDWIS rule codes -> plain names (EPA SDWIS/Fed data dictionary).
RULES = {
    "110": "Total Coliform Rule", "111": "Revised Total Coliform Rule", "121": "Surface Water Treatment Rule",
    "122": "Long Term 1 Enhanced Surface Water Treatment Rule", "123": "Long Term 2 Enhanced Surface Water Treatment Rule",
    "130": "Filter Backwash Rule", "140": "Ground Water Rule", "210": "Stage 1 Disinfectants and Disinfection Byproducts Rule",
    "220": "Stage 2 Disinfectants and Disinfection Byproducts Rule", "230": "Total Trihalomethanes",
    "310": "Volatile Organic Chemicals", "320": "Synthetic Organic Chemicals", "331": "Nitrates",
    "332": "Arsenic", "333": "Inorganic Chemicals", "340": "Radionuclides", "350": "Lead and Copper Rule",
    "410": "Public Notice Rule", "420": "Consumer Confidence Rule", "430": "Miscellaneous", "500": "Other",
}
# Contaminant codes seen in NC health-based violations -> names.
CONTAMINANTS = {
    "8000": "E. coli / coliform", "3100": "Coliform", "3014": "E. coli", "1040": "Nitrate", "1041": "Nitrite",
    "1038": "Nitrate-nitrite", "1005": "Arsenic", "2950": "Total trihalomethanes", "2456": "Haloacetic acids",
    "0999": "Chlorine", "1006": "Chloramine", "1008": "Chlorine dioxide", "1011": "Bromate", "1009": "Chlorite",
    "0200": "Surface water treatment", "0300": "Interim enhanced surface water treatment",
    "0800": "Long term 2 surface water treatment", "0700": "Ground water treatment", "2920": "Total organic carbon",
    "4000": "Gross alpha", "4006": "Uranium", "4010": "Combined radium", "4100": "Gross beta", "5000": "Lead and copper",
    "1025": "Fluoride", "1045": "Selenium", "1074": "Antimony", "1010": "Barium", "2010": "Benzene",
}
CATEGORIES = {"MCL": "Over a legal limit", "MRDL": "Over a disinfectant limit", "TT": "Treatment step missed"}

# UCMR 5 names -> app ids. Values are reported in ug/L; PFAS are converted to ppt (ng/L).
UCMR_IDS = {
    "PFOA": "pfoa", "PFOS": "pfos", "PFHxS": "pfhxs", "PFNA": "pfna", "HFPO-DA": "genx", "PFBS": "pfbs",
    "PFBA": "pfba", "PFHxA": "pfhxa", "PFHpA": "pfhpa", "PFPeA": "pfpea", "PFDA": "pfda", "lithium": "lithium",
}


def fetch(path):
    """All rows of an Envirofacts query, paged 5,000 at a time."""
    rows, start = [], 0
    while True:
        url = f"{EF}/{path}/ROWS/{start}:{start + 4999}/JSON"
        for attempt in range(4):
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "AquaShield-data-pipeline"})
                with urllib.request.urlopen(req, timeout=120) as r:
                    page = json.load(r)
                break
            except Exception as e:  # network hiccups: retry, then give up loudly
                if attempt == 3:
                    sys.exit(f"Failed: {url}: {e}")
                time.sleep(3 * (attempt + 1))
        if isinstance(page, dict) and "error" in page:
            sys.exit(f"Envirofacts error for {url}: {page['error']}")
        rows += page
        if len(page) < 5000:
            return rows
        start += 5000


def day(value):
    return value[:10] if value else None


def load_systems():
    rows = fetch("WATER_SYSTEM/PRIMACY_AGENCY_CODE/NC/PWS_TYPE_CODE/CWS/PWS_ACTIVITY_CODE/A")
    systems = {}
    for r in rows:
        phone = (r.get("phone_number") or "").strip()
        systems[r["pwsid"]] = {
            "name": (r.get("pws_name") or "").strip(),
            "population": r.get("population_served_count") or 0,
            "sourceWater": {"SW": "surface", "GW": "ground", "SWP": "surface", "GWP": "ground",
                            "GU": "ground"}.get(r.get("primary_source_code") or r.get("gw_sw_code") or "", None),
            "phone": phone or None,
            "zips": [],
            "lead90": None, "copper90": None, "ucmr5": [], "violations": [], "ccr": None,
        }
    print(f"{len(systems)} active NC community water systems")
    return systems


def add_lead_copper(systems):
    samples = {s["sample_id"]: s for s in fetch("LCR_SAMPLE/PRIMACY_AGENCY_CODE/NC")}
    latest = {}
    for r in fetch("LCR_SAMPLE_RESULT/PRIMACY_AGENCY_CODE/NC"):
        s = samples.get(r["sample_id"])
        code = r.get("contaminant_code")
        if not s or code not in ("PB90", "CU90") or r.get("sample_measure") is None:
            continue
        end = day(s.get("sampling_end_date"))
        key = (r["pwsid"], code)
        if key not in latest or (end or "") > (latest[key]["periodEnd"] or ""):
            mg = float(r["sample_measure"])
            latest[key] = {"value": round(mg * 1000, 2) if code == "PB90" else round(mg, 3),
                           "unit": "ppb" if code == "PB90" else "mg/L",
                           "periodStart": day(s.get("sampling_start_date")), "periodEnd": end}
    for (pwsid, code), v in latest.items():
        if pwsid in systems:
            systems[pwsid]["lead90" if code == "PB90" else "copper90"] = v


def add_violations(systems):
    for r in fetch("VIOLATION/PRIMACY_AGENCY_CODE/NC/IS_HEALTH_BASED_IND/Y"):
        begin = day(r.get("compl_per_begin_date"))
        if r["pwsid"] not in systems or not begin or begin < VIOLATIONS_SINCE:
            continue
        systems[r["pwsid"]]["violations"].append({
            "id": r["violation_id"],
            "rule": RULES.get(r.get("rule_code") or "", "Drinking water rule"),
            "contaminant": CONTAMINANTS.get(r.get("contaminant_code") or ""),
            "category": CATEGORIES.get(r.get("violation_category_code") or "", "Health-based violation"),
            "begin": begin, "end": day(r.get("compl_per_end_date")),
            "resolved": day(r.get("rtc_date")),
            "tier1": r.get("public_notification_tier") == 1,
        })
    for s in systems.values():
        s["violations"].sort(key=lambda v: v["begin"], reverse=True)


def add_ucmr5(systems, folder):
    files = glob.glob(os.path.join(folder, "UCMR5_All*.txt"))
    if not files:
        sys.exit(f"No UCMR5_All*.txt in {folder}")
    agg = defaultdict(lambda: {"samples": 0, "detects": 0, "max": 0.0, "sum": 0.0, "last": ""})
    for path in files:
        with open(path, encoding="latin-1", newline="") as f:
            for r in csv.DictReader(f, delimiter="\t"):
                if r["State"] != "NC" or r["PWSID"] not in systems or r["Contaminant"] not in UCMR_IDS:
                    continue
                a = agg[(r["PWSID"], r["Contaminant"])]
                a["samples"] += 1
                d = datetime.strptime(r["CollectionDate"], "%m/%d/%Y").date().isoformat()
                a["last"] = max(a["last"], d)
                if r["AnalyticalResultsSign"] == "=" and r["AnalyticalResultValue"]:
                    v = float(r["AnalyticalResultValue"])
                    v = v if r["Contaminant"] == "lithium" else v * 1000  # ug/L -> ng/L
                    a["detects"] += 1
                    a["sum"] += v
                    a["max"] = max(a["max"], v)
    for (pwsid, name), a in agg.items():
        systems[pwsid]["ucmr5"].append({
            "id": UCMR_IDS[name], "unit": "ppb" if name == "lithium" else "ppt",
            "samples": a["samples"], "detects": a["detects"],
            "max": round(a["max"], 2) if a["detects"] else None,
            "averageDetected": round(a["sum"] / a["detects"], 2) if a["detects"] else None,
            # Non-detects count as zero: the closest public stand-in for the yearly average a limit applies to.
            "average": round(a["sum"] / a["samples"], 2) if a["samples"] else None,
            "lastSample": a["last"],
        })
    for s in systems.values():
        s["ucmr5"].sort(key=lambda u: u["id"])
    with open(os.path.join(folder, "UCMR5_ZIPCodes.txt"), encoding="latin-1", newline="") as f:
        for r in csv.DictReader(f, delimiter="\t"):
            if r["PWSID"] in systems and r["ZIPCODE"] not in systems[r["PWSID"]]["zips"]:
                systems[r["PWSID"]]["zips"].append(r["ZIPCODE"])
    for s in systems.values():
        s["zips"].sort()


def add_curated(systems):
    with open(CURATED, encoding="utf-8") as f:
        curated = json.load(f)
    for pwsid, ccr in curated["reports"].items():
        if pwsid not in systems:
            sys.exit(f"Curated report for unknown PWSID {pwsid}")
        systems[pwsid]["ccr"] = ccr


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--ucmr5-dir", required=True)
    args = ap.parse_args()
    systems = load_systems()
    add_lead_copper(systems)
    add_violations(systems)
    add_ucmr5(systems, args.ucmr5_dir)
    add_curated(systems)
    out = {
        "built": date.today().isoformat(),
        "violationsSince": VIOLATIONS_SINCE,
        "sources": [
            {"name": "EPA Safe Drinking Water Information System (SDWIS)",
             "url": "https://www.epa.gov/ground-water-and-drinking-water/safe-drinking-water-information-system-sdwis-federal-reporting"},
            {"name": "EPA Fifth Unregulated Contaminant Monitoring Rule (UCMR 5), final data Aug 2026",
             "url": "https://www.epa.gov/dwucmr/occurrence-data-unregulated-contaminant-monitoring-rule"},
        ],
        "systems": {k: systems[k] for k in sorted(systems)},
    }
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    with_data = sum(1 for s in systems.values() if s["lead90"] or s["ucmr5"] or s["ccr"])
    print(f"Wrote {OUT}: {len(systems)} systems, {with_data} with results, {os.path.getsize(OUT) // 1024} KB")


if __name__ == "__main__":
    main()
