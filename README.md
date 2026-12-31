<h1 align="center">AquaShield</h1>

<p align="center">
  <b>Know what's in your tap water, what it means for your family, and what to do about it.</b><br>
  A private, on-device iOS app for North Carolina homes on city water or private wells.
</p>

<p align="center">
  <img src="AppStore-Screenshots/iPhone-6.3in/03-dashboard-city.png" width="230" alt="Dashboard with the Water Health Score dial">
  <img src="AppStore-Screenshots/iPhone-6.3in/05-kitchen-water-health-score.png" width="230" alt="Kitchen tap Water Health Score with filter effects">
  <img src="AppStore-Screenshots/iPhone-6.3in/06-what-to-do.png" width="230" alt="What to do: free fixes first, then certified treatment">
</p>

---

## Try it

- **TestFlight:** _coming soon — public link will be added here._ <!-- TESTFLIGHT_LINK -->
- **Build it yourself:** see [Getting started](#getting-started). Turn on **Demo Mode** in Settings to explore with sample households.

---

## The problem

- **Safe-looking water isn't proof of safe water.** Lead, arsenic, nitrate and PFAS have no color, smell or taste.
- **Private wells have no federal oversight.** Owners are responsible for their own testing, and many never test.
- **City water can change on the way to your tap** through service lines and home plumbing.
- **Lab reports and utility reports are hard to read**, so results often go unused.

AquaShield turns test results, utility data and filter certifications into a clear score per tap, flags real risks for the people in the home, and points to the next step.

---

## Features

### Address-first setup
- Enter your address and AquaShield estimates whether the home is on **city water or a private well**, by checking it against EPA's community water system service-area boundaries **on the device**.
- You confirm the result with one tap, and the whole app adapts. City homes never see well-only content, and vice versa.
- Welcome and setup run once, and progress is saved at every step.

### Dashboard and Water Health Score
- One screen with the overall score, active alerts, filter status, next test due and the top recommended action.
- A **score for each tap** (kitchen drinking water, showers, whole house) that accounts for the filters installed at that tap.
- **The worst contaminant drives the score.** A dangerous reading is never averaged away by good ones, and missing tests lower the confidence rather than inflating the score.

### My Water
- Latest results, full history, and trend charts for every contaminant, with the limit marked.
- **Scan a paper lab report** with the camera. Text recognition runs on the device, and you review every value before it's saved.
- Manual entry for lab, county health department and home-kit results, with unit conversion and non-detect handling.
- **City mode:** enter your utility's annual water quality report (Consumer Confidence Report).
- Detail pages for each contaminant: what it is, where it comes from, health effects and how to test.

### Filters checked against certifications
- Add the drinking-water, whole-house and shower filters installed in your home.
- Reductions are based on **individual NSF/ANSI certification claims**, not marketing. A claim only counts if your water is within the level it was tested at and the filter isn't past its replacement date.
- Shower filters count for chlorine only, because that's all the shower standard (NSF/ANSI 177) covers.
- Germs are held to a stricter bar: UV counts only if it is **NSF/ANSI 55 Class A**, NSF/ANSI 244 units count only on treated city water, and cyst claims count for cysts only.

### Household risk
- Optional profiles for each family member (nickname only): age group, pregnancy, infants on formula, how much tap water they drink.
- Shows **who is most exposed to which contaminant**. It screens for exposure risk; it never diagnoses.
- Critical safety alerts, e.g. high-nitrate water must never be used for infant formula, because boiling concentrates nitrate.

### What to do
- A remediation plan with **no-cost fixes first** (flushing taps, cold water for cooking, well disinfection, lead service line checks), then certified treatment options compared side by side.
- Basic care guidance for skin dryness or irritation from hard or chlorinated water, with red flags that point to a doctor.

### Stays useful over time
- Filter replacement and well-testing reminders.
- **Storm/flood mode**, infant mode and boil-water guidance, with optional National Weather Service alerts.
- Shareable **PDF report** for a doctor, landlord or well contractor.

### Get help and learn
- Find testing options and assistance programs in your county.
- Short Learn articles with quizzes, and **Report Quest**, a guided, game-style walkthrough of reading a real lab report.
- Area risk maps for well owners, built from NC census-tract well-testing data (see below).

### Look up any NC water, free
- **Instant utility lookup** by address or ZIP: lead and copper (90th percentile), health-based violations since 2016, and EPA UCMR 5 PFAS and lithium results for 1,978 NC community water systems, bundled in the app. Raleigh adds its yearly report values. A link to EWG's Tap Water Database is offered, never copied.
- Private-well addresses get a clear "your well is not in any database" answer and a path to testing.

### Testing near me
- Wake County's lab and drop-off sites, fees, a **subsidy checker** (at-or-below the county's income limits), a test-picker wizard and a bottle-by-bottle sample guide, each labelled with the date it was verified.

### Community (opt-in)
- **Community water map**: share a result as ZIP + month + below/near/above only. Areas appear only after 3 shared results.
- **Sponsor a test** links to a partner's donation page; the app only shows a county total.
- **Test-strip screening** reads a strip photo against its chart on the phone. It is labelled screening only and is not yet validated.
- **Event mode** for a library or school testing day: sample IDs, cost split, printable sign-up and intake sheets.

### Family health (pattern screening, not diagnosis)
- Profiles by nickname; only a parent or guardian adds a child. Optional Face ID / passcode lock.
- Tap a code-built 3D figure (or a plain list) to log skin, hair and felt symptoms in a few taps.
- Matches say **"consistent with"** or **"worth testing for"**, never "caused by", and always show the level, the limit and the source. Links not yet checked against a source are labelled **Under expert review**.
- Urgent signs (blue skin or lips, blood, fainting, severe dehydration, rash with fever) always show a care prompt first.
- Timeline of symptoms beside water events, and a doctor-visit PDF.
- Every screen shows: *"AquaShield screens for patterns. It does not diagnose disease. Only a clinician can diagnose you. If you are worried, see a doctor."*

### Household check
- Plants, pets, garden and farm animals: advice matched to what the water shows, including a chlorine/chloramine warning wherever tap water meets fish or amphibians and a sodium warning for softened water.
- One household treatment plan by **NSF/ANSI standard** (42, 44, 53, 55, 58), never by brand, each with a low-cost interim step and upkeep.

### Accessible by default
- English and Spanish throughout.
- Dynamic Type, VoiceOver labels on every chart and score, Dark Mode and Reduce Motion support.
- Status is always shown with an icon and a label, never color alone.

---

## Privacy

- **Household and health data stay on your phone.** No accounts, no analytics, no ads, no tracking.
- **Family health notes** are kept in one file with complete file protection (unreadable while the phone is locked), excluded from iCloud and computer backups, and never sent anywhere. A doctor-visit PDF only leaves if you share it.
- Your address is sent only to Apple to find its location. The water-system and utility lookups run on the device from bundled data.
- The only server the app writes to is Apple's **CloudKit public database**, and only if you turn on the community map and tap **Share** on a result. What's shared: ZIP code, month, well or city, and below / near / above per contaminant. Never your address, name, exact values or health notes. You can delete a shared result at any time.
- Weather alerts (National Weather Service), nearby-help search (Apple Maps) and the community map are **opt-in** and use the coarsest location that works.
- Every outbound request is listed in **Settings → Privacy & Sources**, and every dataset, with its date and link, in **Settings → Data & Sources**.

---

## Data and research

| Data | Source | Date |
|---|---|---|
| Drinking water limits (MCLs, action levels, health advisories) | [U.S. EPA National Primary Drinking Water Regulations](https://www.epa.gov/ground-water-and-drinking-water/national-primary-drinking-water-regulations) and the linked EPA rule pages | Checked Dec 23, 2026 |
| Water system service areas | [U.S. EPA Community Water System Service Area Boundaries](https://www.epa.gov/ground-water-and-drinking-water/community-water-system-service-area-boundaries) | Downloaded Oct 24, 2026 |
| Private well test data | [NCWELL database](https://doi.org/10.15139/S3/BDQG9O) (Eaves et al., UNC Superfund Research Program) | Tests 1998–2019, published 2021 |
| Census tract geometry | U.S. Census TIGER/Line, NC tracts | — |
| Certified filters | [NSF certified product listings](https://info.nsf.org/Certified/DWTU/) | Checked Dec 23, 2026 |
| Utility results (lead/copper 90th percentile, violations, UCMR 5) | [EPA Envirofacts SDWIS](https://enviro.epa.gov/) and [EPA UCMR 5 data](https://www.epa.gov/dwucmr/occurrence-data-unregulated-contaminant-monitoring-rule), built by `DataPipeline/build_utility_quality.py` | Built Dec 2026 |
| Raleigh yearly report values | City of Raleigh 2025 water quality report (`DataPipeline/curated_ccr.json`) | Checked Dec 2026 |
| Wake County testing sites, fees and subsidy | Wake County Environmental Services, water quality testing | Verified Dec 31, 2026; re-verify by Jan 30, 2027 |
| Health links shown in Family health | Perkin et al., *J Allergy Clin Immunol* 2016; EPA private-well and secondary-standard pages; CDC/ATSDR nitrate and arsenic pages | Checked Dec 31, 2026; others marked "Under expert review" |
| Hardness scale | [USGS Water Science School](https://www.usgs.gov/water-science-school/science/hardness-water) | Checked Dec 23, 2026 |

**Source tracking.** Every limit carries its source name, URL and the date it was checked against that page (`ContaminantLimits.json`, with the notes in `VerificationRegister.json`). Lead uses EPA's 10 ppb action level under the Lead and Copper Rule Improvements; radon is compared with EPA's never-finalized 4,000 pCi/L proposal and says so; GenX keeps EPA's 10 ppt limit and notes its proposed rescission.

**Well risk model.** The repo includes a Python pipeline that estimates, for each NC census tract, the likelihood of elevated **arsenic, lead, manganese and nitrate** in private wells. It combines NCWELL testing data with local geology features, compares against a baseline, checks calibration and feature importance, and exports the results the app uses for its area maps. These are area-level estimates, not a substitute for testing your own well.

**Example data.** County trend data and some county well figures are placeholders until real aggregates are available. Every screen that uses them says **"Example data"**, and they are never shown as real measurements. The bundled filters are real NSF-listed models, each linked to its listing.

---

## Tech stack

- **Swift + SwiftUI**, no third-party packages
- **SwiftData** for user data; versioned bundled JSON for reference data
- **Swift Charts** for all visualizations
- **MapKit** for address search and service-area maps
- **VisionKit + Vision** for on-device lab report scanning
- **CloudKit** public database for the opt-in community map only
- **RealityKit** for the code-built body figure
- **XCTest and Swift Testing** unit and UI tests, including relaunch/persistence tests and automated screenshots
- **Python** (pandas, geopandas, scikit-learn, matplotlib) for the well risk model and boundary data

---

## Repository layout

```
AquaShield/
├── AquaShield/                  # Xcode project
│   ├── AquaShield/
│   │   ├── App/                 # App state, settings, privacy & sources, demo mode
│   │   ├── Data/                # Scoring, risk, interpretation, filters, household,
│   │   │                        # remediation, location lookup, reference data
│   │   ├── DesignSystem/        # Tokens, components, step-by-step flows, gallery
│   │   ├── Drafts/              # Saved progress for every multi-step flow
│   │   ├── Help/                # Help finder, programs, storm mode
│   │   ├── Quest/               # Report Quest (guided lab-report walkthrough)
│   │   ├── RiskCheck/           # Household risk questions
│   │   ├── Scanner/             # Camera, OCR and lab report parser
│   │   ├── UI/                  # Dashboard, My Water, filters, household, learn…
│   │   └── *.json / *.geojson   # Bundled reference data with source metadata
│   ├── AquaShieldTests/         # Unit tests
│   └── AquaShieldUITests/       # UI, persistence and screenshot tests
├── DataPipeline/                # Builds the NC water-system boundary file from EPA data
├── step1_map.py … step6_export.py   # Well risk model pipeline
├── data/                        # Raw and processed inputs for the model
├── outputs/                     # Model maps, calibration and importance plots
└── app/                         # Early web prototype of the tract risk map
```

---

## Getting started

**Requirements:** a Mac with Xcode 27 or later, and an iPhone or iPhone simulator running iOS 26 or later. No third-party packages to install.

```bash
git clone https://github.com/aakarshkachalia/AquaShield.git
cd AquaShield
open AquaShield/AquaShield.xcodeproj
```

1. Choose the **AquaShield** scheme and an iPhone (or simulator).
2. To run on your own iPhone, pick your team under **Signing & Capabilities** for the app and both test targets.
3. Press **⌘R**. To explore without your own data, turn on **Demo Mode** in Settings to load sample households; demo data never mixes with real data.

**Run tests:** press **⌘U** with the **AquaShield** scheme. (The **AquaShieldDemo** scheme only records a paced demo tour.)

**Set up Python** (3.10 or later; only the data pipeline needs it):
```bash
python3 -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
```

**Rebuild the water-system boundaries:**
```bash
python DataPipeline/fetch_nc_water_systems.py
```

**Rebuild the utility results** (download EPA's UCMR 5 by-state files and `UCMR5_ZIPCodes` first):
```bash
python DataPipeline/build_utility_quality.py --ucmr5-dir /path/to/ucmr5
```

**Set up the community map** (CloudKit, container `iCloud.com.aakarshkachalia.aquashieldnc`): in the CloudKit Console, create record types `SharedResult` (`zip` Queryable and Sortable) and `SponsorTally`, make `SponsorTally` writable only by the maintainer's role, and deploy the schema to Production before release. The record fields are documented at the top of `CommunityStore.swift`.

**Re-run the well risk model:** run `step1_map.py` through `step6_export.py` in order from the repo root.

---

## Disclaimer

AquaShield provides **educational information, not medical advice**, and does not diagnose any condition. Results depend on the data entered and on area-level estimates. Always confirm with a state-certified laboratory and talk to a doctor about health concerns. AquaShield is not affiliated with EPA, NSF or any filter manufacturer, and receives no payment for recommendations.

---

## Author

Built by **Aakarsh Kachalia**, Cary, North Carolina.

## License

AquaShield's code is released under the [MIT License](LICENSE). Bundled public datasets keep their original terms; see the data sources above.
