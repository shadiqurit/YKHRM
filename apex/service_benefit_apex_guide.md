# Oracle APEX Setup Guide — Service Benefit & Notice Pay Console (Page `100`), Option 1 (Page `101`), Option 2 (Page `102`) & Notice Pay (Page `103`)

## 1. Calculation Rules (Option 1, Option 2 & Notice Pay Computed & Stored Together)

Whenever a **TEMP** or **FINAL** calculation is applied, **Option 1 (Page 101)**, **Option 2 (Page 102)**, and **Notice Pay (Page 103)** are calculated and stored together on the same `HRM.EMP_SERVICE_BENEFIT` record (and locked together upon Final Submit):

| Service Length | Option 1 — Slab-Based (Page `101`) | Option 2 — Basic by Years (Page `102`) | Notice Pay (Page `103`) |
|---|---|---|---|
| `< 3` months | Not eligible (`0`, excluded from Page 101) | Not eligible (`0`, excluded from Page 102) | **2 Months Basic** (`ROUND(ABASIC * 2)`) |
| `3` to `11` months (`0` completed years) | **Treated as 1 year (`7` days)** → `ROUND(1 * (ABASIC / 30) * 7)` | **1 Month Basic Salary** (`ROUND(ABASIC)`) | **2 Months Basic** (`ROUND(ABASIC * 2)`) |
| `1` to `3` completed years | `7` days/year → `ROUND(Years * (ABASIC / 30) * 7)` | `ROUND(Years * ABASIC)` | **2 Months Basic** (`ROUND(ABASIC * 2)`) |
| `4` to `9` completed years | `15` days/year → `ROUND(Years * (ABASIC / 30) * 15)` | `ROUND(Years * ABASIC)` | **2 Months Basic** (`ROUND(ABASIC * 2)`) |
| `10+` completed years | `30` days/year → `ROUND(Years * (ABASIC / 30) * 30)` | `ROUND(Years * ABASIC)` | **2 Months Basic** (`ROUND(ABASIC * 2)`) |

- **Notice Pay Rules (Page `103`):**
  - **Every active employee** (regardless of service length, including `< 3` months) gets **2 Months Basic Salary** (`NOTICE_PAY_MONTHS = 2`, `NOTICE_TOTAL_SALARY = ROUND(ABASIC * 2)`).
  - **Stamp deduction:** `10` if Total Salary `> 10`, else `0`.
  - **Net Pay:** `Total Salary - Stamp`.
- **Production-Based Employees (`PR_DEPARTMENT.TYPE = 'P'`, joined via `PR_EMPLOYEE_LIST.SEC_ID = PR_DEPARTMENT.DPT_ID`):** Both **Gross Salary (`AGROSS`)** and **Basic Salary (`ABASIC`)** are overridden to **`9,000`** for **Option 1, Option 2, and Notice Pay** (even if raw `ABASIC` in `PR_EMPLOYEE_LIST` is `0` or another amount). Fixed salary employees (`TYPE = 'F'`) use their actual `AGROSS` / `ABASIC`.
- **Stamp deduction (all 3 sheets):** `10` if Total `> 10`, else `0`.
- **Payable / Net Pay:** `Total - Stamp`.

> **Business Rules:**
> - Already-inactive / settled employees are kept completely separate and do **not** have records in `HRM.EMP_SB_EMPLOYEE` or `HRM.EMP_SERVICE_BENEFIT`.
> - Only active employees (`EMP_STATUS = 'A'`, not in `HRM.EMP_ENDED`) with `LAST_WORKING_DAY >= JOINING_DATE` and `ABASIC > 0` (or `TYPE = 'P'`) can be selected, queued, calculated, and finalized.
> - Active employees with `< 3` months service are marked **Notice Pay Only (`< 3 Mon`)**: they receive Notice Pay on Page `103` while their Service Benefit amounts stay `0` and they are excluded from Page `101` & Page `102`.
> - After calculation/payment, HR ends (`HRM.EMP_ENDED`) and inactivates (`PR_EMPLOYEE_LIST.EMP_STATUS = 'I'`) those employees manually in the existing Employee End screen.

---

## 2. Deploy Database Objects (Run in `HRM` Schema)

### Option A — Fresh Database Setup (Run in Order)
1. `sql/00_EMP_SB_EMPLOYEE.sql` — Active employee queue table & triggers.
2. `sql/01_EMP_SERVICE_BENEFIT.sql` — Service benefit & notice pay table (Option 1 + Option 2 + Notice Pay columns), constraints, unique index on `FINAL` per `EMP_ID`, sequence, and `TRG_EMP_SB_PROTECT_FINAL`.
3. `sql/02_V_EMP_SERVICE_BENEFIT.sql` — Creates `HRM.V_EMP_SERVICE_BENEFIT` and `HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE`.
4. `sql/03_PKG_SERVICE_BENEFIT.sql` — Creates `HRM.PKG_SERVICE_BENEFIT`.

### Option B — Upgrading an Existing Database (Keeps Existing Data)
1. *(If upgrading from pre-Option-2 schema)* Run `sql/04_MIGRATE_OPTION2_AND_3MONTHS.sql` first.
2. Run `sql/05_MIGRATE_NOTICE_PAY.sql` — Adds `NOTICE_PAY_MONTHS`, `NOTICE_TOTAL_SALARY`, `NOTICE_STAMP_AMT`, `NOTICE_NET_PAY`, backfills existing rows (`2 * ABASIC`), relaxes `CK_EMP_SB_MONTHS` to `>= 0`, and updates `TRG_EMP_SB_PROTECT_FINAL`.
3. Run `sql/02_V_EMP_SERVICE_BENEFIT.sql` — Recompiles views.
4. Run `sql/03_PKG_SERVICE_BENEFIT.sql` — Recompiles package.

---

## 3. APEX Page `100` — Modern Service Benefit & Notice Pay Console (100% AJAX)

### Copy-Paste Mapping in Oracle APEX Page Designer (Page `100`)

| APEX Page `100` Location | File to Paste | Notes |
|---|---|---|
| **Body Region** (`PL/SQL Dynamic Content`) | `apex/page_100/01_region_plsql_dynamic_content.sql` | Set Region Template to **Blank with Attributes**. Includes **Print Option 1 (Page 101)**, **Print Option 2 (Page 102)** & **Print Notice Pay (Page 103)** buttons and 7 KPI cards. |
| **Page → CSS → Inline** | `apex/page_100/02_page_css_inline.css` | All classes are scoped with `.yk-*`. |
| **Page → JavaScript → File URLs** | Upload `apex/page_100/03_page_js_functions.js` to **Shared Components → Static Application Files**, then reference `#APP_FILES#03_page_js_functions.js` (or `#APP_IMAGES#03_page_js_functions.js` on APEX ≤ 21.1) | Exceeds APEX's 32,767-char inline JS limit; leave **Function and Global Variable Declaration** empty. |
| **Page → JavaScript → Execute when Page Loads** | `apex/page_100/04_page_js_onload.js` | Calls `window.YKSB.init()`. |
| **Processing → Ajax Callback** | `apex/page_100/05_ajax_callback_SB_PAGE100_AJAX.sql` | Set Process **Name** = `SB_PAGE100_AJAX` (exact match). |

---

## 4. APEX Page `101` — Option 1 Print Sheet (Slab-Based: 3–11 Mon = 1 Yr / 7 Days, 1–3 Yrs = 7, 4–9 Yrs = 15, 10+ Yrs = 30)

### Filter Region Items (give the filter region CSS class `no-print`)
- `P101_RECORD_TYPE` — Select List (`Report Type`, default `FINAL`, Display Null = `No`):
  - `Final Report (Final Submitted)` → `FINAL`
  - `Temporary Report (All Temporary)` → `TEMP`
  - `Active Queue (Not Finalized)` → `ELIGIBLE`
- `P101_DPT_ID` — Select List (`Section`, Display Null = `Yes`, Null Display Value = `- All Sections -`):
  ```sql
  SELECT SEC_NAME d, SEC_ID r
    FROM HRM.PR_SECTION
   ORDER BY SEC_NAME
  ```
- `P101_FROM_DATE` — Date Picker (`From Date`, Format Mask = `DD-MON-YYYY`, optional)
- `P101_TO_DATE` — Date Picker (`To Date`, Format Mask = `DD-MON-YYYY`, optional)
- `P101_EMP_ID` — Popup LOV (`Employee`, optional)

### Region: Date-Wise Service Benefit Sheet (Option 1)
- **Region Type:** `PL/SQL Dynamic Content` (Classic)
- **PL/SQL Source:** Paste `apex/page_101_report.sql`.

---

## 5. APEX Page `102` — Option 2 Print Sheet (Basic Salary × Completed Years & 3–11 Months = 1 Month Basic)

Matches `Service Benefit Sheet - Option 2.pdf` (12 columns: `SL`, `Card No`, `Name / Designation`, `Joining Date`, `Last Working Day`, `Service Length (Completed Years)`, `Gross Salary`, `Basic Salary`, `Total Service Benefit`, `Stamp`, `Payable Amount`, `Signature`, with `TOTAL` row summing Total Service Benefit, Stamp, and Payable Amount).

### Filter Region Items (give the filter region CSS class `no-print`)
- `P102_RECORD_TYPE` — Select List (`Report Type`, default `FINAL`, Display Null = `No`):
  - `Final Report (Final Submitted)` → `FINAL`
  - `Temporary Report (All Temporary)` → `TEMP`
  - `Active Queue (Not Finalized)` → `ELIGIBLE`
- `P102_DPT_ID` — Select List (`Section`, Display Null = `Yes`, Null Display Value = `- All Sections -`):
  ```sql
  SELECT SEC_NAME d, SEC_ID r
    FROM HRM.PR_SECTION
   ORDER BY SEC_NAME
  ```
- `P102_FROM_DATE` — Date Picker (`From Date`, Format Mask = `DD-MON-YYYY`, optional)
- `P102_TO_DATE` — Date Picker (`To Date`, Format Mask = `DD-MON-YYYY`, optional)
- `P102_EMP_ID` — Popup LOV (`Employee`, optional)

### Region: Date-Wise Service Benefit Sheet (Option 2)
- **Region Type:** `PL/SQL Dynamic Content` (Classic)
- **PL/SQL Source:** Paste `apex/page_102_report.sql`.
- **Local HTML Preview:** Open `preview/service_benefit_option2_preview.html` in any browser to inspect the exact A4 landscape print layout before pasting into APEX.

---

## 6. APEX Page `103` — Notice Pay Salary Sheet (2 Months Basic Salary)

Matches `Notice Pay Salary Sheet.pdf` with the Service Benefit print layout (11 columns: `SL`, `Card No`, `Name / Designation`, `Join Date`, `Gross Salary`, `Basic Salary`, `Notice Pay Month`, `Total Salary`, `Stamp`, `Net Pay`, `Signature`, with `TOTAL` row summarizing Total Salary and Net Pay, 11 rows per A4 landscape page, and 4 signature blocks at the bottom).

### Filter Region Items (give the filter region CSS class `no-print`)
- `P103_RECORD_TYPE` — Select List (`Report Type`, default `FINAL`, Display Null = `No`):
  - `Final Report (Final Submitted)` → `FINAL`
  - `Temporary Report (All Temporary)` → `TEMP`
  - `Active Queue (Not Finalized)` → `ELIGIBLE`
- `P103_DPT_ID` — Select List (`Section`, Display Null = `Yes`, Null Display Value = `- All Sections -`):
  ```sql
  SELECT SEC_NAME d, SEC_ID r
    FROM HRM.PR_SECTION
   ORDER BY SEC_NAME
  ```
- `P103_FROM_DATE` — Date Picker (`From Date`, Format Mask = `DD-MON-YYYY`, optional)
- `P103_TO_DATE` — Date Picker (`To Date`, Format Mask = `DD-MON-YYYY`, optional)
- `P103_EMP_ID` — Popup LOV (`Employee`, optional)

### Region: Notice Pay Salary Sheet
- **Region Type:** `PL/SQL Dynamic Content` (Classic)
- **PL/SQL Source:** Paste `apex/page_103_report.sql`.
- **Local HTML Preview:** Open `preview/notice_pay_preview.html` in any browser to inspect the exact A4 landscape print layout before pasting into APEX.
