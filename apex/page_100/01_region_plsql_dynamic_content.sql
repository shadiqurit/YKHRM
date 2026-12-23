/* ============================================================================
   apex/page_100/01_region_plsql_dynamic_content.sql
   Oracle APEX Page 100 — PL/SQL Dynamic Content Region Source
   "Service Benefit Management Console (Active Employees Only)"

   APEX Region Settings:
     - Region Type : PL/SQL Dynamic Content (Classic) or Dynamic Content
     - Template    : Blank with Attributes (recommended for clean modern layout)

   Companion Page 100 Files:
     - Page CSS -> Inline                                 : 02_page_css_inline.css
     - Page JS  -> Function and Global Variable Decl.     : 03_page_js_functions.js
     - Page JS  -> Execute when Page Loads                : 04_page_js_onload.js
     - Processing -> Ajax Callback (Name: SB_PAGE100_AJAX): 05_ajax_callback_SB_PAGE100_AJAX.sql
   ============================================================================ */

DECLARE
    v_today_iso      VARCHAR2 (10) := TO_CHAR (TRUNC (SYSDATE), 'YYYY-MM-DD');
    v_today_dmy      VARCHAR2 (11) := TO_CHAR (TRUNC (SYSDATE), 'DD-MON-YYYY');
    v_report_url_1   VARCHAR2 (1000);
    v_report_url_2   VARCHAR2 (1000);
    v_report_url_3   VARCHAR2 (1000);
BEGIN
    v_report_url_1 := 'f?p=' || v ('APP_ID') || ':101:' || v ('APP_SESSION');
    v_report_url_2 := 'f?p=' || v ('APP_ID') || ':102:' || v ('APP_SESSION');
    v_report_url_3 := 'f?p=' || v ('APP_ID') || ':103:' || v ('APP_SESSION');

    htp.p ('<div id="yk-sb-app" class="yk-sb-app" data-report-url="' || htf.escape_sc (v_report_url_1) || '" data-report-url-opt2="' || htf.escape_sc (v_report_url_2) || '" data-report-url-notice="' || htf.escape_sc (v_report_url_3) || '">');

    /* ---- Top Header ---- */
    htp.p (q'[
  <div class="yk-sb-header">
    <div>
      <div class="yk-sb-eyebrow">Y. K. KNITWEAR LIMITED &bull; HRM</div>
      <h1 class="yk-sb-title">Service Benefit &amp; Notice Pay Console</h1>
      <p class="yk-sb-subtitle">Select active employees, apply Service Benefit Option 1 (Slab), Option 2 (Basic &times; Years) &amp; Notice Pay (2 Months Basic), track payments, and print Page 101 / 102 / 103.</p>
    </div>
    <div class="yk-sb-header-actions">
      <button type="button" class="yk-btn yk-btn-ghost" id="yk-btn-refresh-all">
        <span>&#8635;</span> Refresh All
      </button>
      <a class="yk-btn yk-btn-primary" id="yk-btn-open-report" href="]' || htf.escape_sc (v_report_url_1) || q'[" target="_blank">
        <span>&#128424;</span> Print Option 1 (Page 101)
      </a>
      <a class="yk-btn yk-btn-teal" id="yk-btn-open-report-opt2" href="]' || htf.escape_sc (v_report_url_2) || q'[" target="_blank">
        <span>&#128424;</span> Print Option 2 (Page 102)
      </a>
      <a class="yk-btn yk-btn-purple" id="yk-btn-open-report-notice" href="]' || htf.escape_sc (v_report_url_3) || q'[" target="_blank">
        <span>&#128424;</span> Print Notice Pay (Page 103)
      </a>
    </div>
  </div>
]');

    /* ---- Toast Container ---- */
    htp.p ('  <div id="yk-toast-wrap" class="yk-toast-wrap" aria-live="polite"></div>');

    /* ---- KPI Summary Cards ---- */
    htp.p (q'[
  <div class="yk-kpi-grid">
    <div class="yk-kpi-card yk-kpi-blue">
      <div class="yk-kpi-label">Active Queue (Pending)</div>
      <div class="yk-kpi-value" id="yk-kpi-pending">0</div>
      <div class="yk-kpi-sub">Waiting for Final Submit</div>
    </div>
    <div class="yk-kpi-card yk-kpi-amber">
      <div class="yk-kpi-label">TEMP Calculated</div>
      <div class="yk-kpi-value" id="yk-kpi-temp">0</div>
      <div class="yk-kpi-sub">Test / Preview rows</div>
    </div>
    <div class="yk-kpi-card yk-kpi-indigo">
      <div class="yk-kpi-label">Final Submitted</div>
      <div class="yk-kpi-value" id="yk-kpi-final">0</div>
      <div class="yk-kpi-sub">Locked &amp; unpaid</div>
    </div>
    <div class="yk-kpi-card yk-kpi-green">
      <div class="yk-kpi-label">Paid Benefits</div>
      <div class="yk-kpi-value" id="yk-kpi-paid">0</div>
      <div class="yk-kpi-sub">Disbursed records</div>
    </div>
    <div class="yk-kpi-card yk-kpi-slate">
      <div class="yk-kpi-label">Opt 1 Final Payable</div>
      <div class="yk-kpi-value" id="yk-kpi-payable">0</div>
      <div class="yk-kpi-sub">Page 101 &bull; BDT (Final + Paid)</div>
    </div>
    <div class="yk-kpi-card yk-kpi-teal">
      <div class="yk-kpi-label">Opt 2 Final Payable</div>
      <div class="yk-kpi-value" id="yk-kpi-payable-opt2">0</div>
      <div class="yk-kpi-sub">Page 102 &bull; BDT (Final + Paid)</div>
    </div>
    <div class="yk-kpi-card yk-kpi-purple">
      <div class="yk-kpi-label">Notice Pay Final Net</div>
      <div class="yk-kpi-value" id="yk-kpi-payable-notice">0</div>
      <div class="yk-kpi-sub">Page 103 &bull; 2 Mon Basic (Final + Paid)</div>
    </div>
  </div>
]');

    /* ---- Global Filter Bar (Inline-Search Popup LOVs: Department, Designation, Active Employee + LWD + Separation) ---- */
    htp.p ('  <div class="yk-filter-card">');
    htp.p ('    <div class="yk-filter-grid">');

    /* 1. Department / Section (Enhanced into Inline-Search Popup LOV) */
    htp.p ('      <div class="yk-field">');
    htp.p ('        <label for="yk-dpt-id">Department / Section</label>');
    htp.p ('        <select id="yk-dpt-id" class="yk-control">');
    htp.p ('          <option value="">-- All Departments / Sections --</option>');

    FOR d IN (
        SELECT v.DPT_ID,
               NVL (v.SEC_NAME, 'Section #' || v.DPT_ID) AS SEC_NAME,
               COUNT (1) AS ACTIVE_CNT
          FROM HRM.V_EMP_INFO v
         WHERE NVL (v.EMP_STATUS, 'I') = 'A'
           AND v.DPT_ID IS NOT NULL
           AND NOT EXISTS
                   (SELECT 1
                      FROM HRM.EMP_ENDED ed
                     WHERE ed.EMP_ID = v.EMP_ID)
         GROUP BY v.DPT_ID, NVL (v.SEC_NAME, 'Section #' || v.DPT_ID)
         ORDER BY NVL (v.SEC_NAME, 'Section #' || v.DPT_ID)
    )
    LOOP
        htp.p ('          <option value="' || d.DPT_ID || '" data-badge="' || d.ACTIVE_CNT || '">'
               || htf.escape_sc (d.SEC_NAME) || '</option>');
    END LOOP;

    htp.p ('        </select>');
    htp.p ('      </div>');

    /* 2. Designation (Enhanced into Inline-Search Popup LOV, cascaded by Department) */
    htp.p ('      <div class="yk-field">');
    htp.p ('        <label for="yk-dsg-id">Designation</label>');
    htp.p ('        <select id="yk-dsg-id" class="yk-control">');
    htp.p ('          <option value="">-- All Designations --</option>');
    htp.p ('        </select>');
    htp.p ('      </div>');

    /* 3. Active Employee (Enhanced into Inline-Search Popup LOV, cascaded by Dept & Desig) */
    htp.p ('      <div class="yk-field">');
    htp.p ('        <label for="yk-emp-id">Active Employee</label>');
    htp.p ('        <select id="yk-emp-id" class="yk-control">');
    htp.p ('          <option value="">-- All Active Employees --</option>');
    htp.p ('        </select>');
    htp.p ('      </div>');

    /* 4. Default Last Working Day (DD-MON-YYYY with calendar picker) */
    htp.p ('      <div class="yk-field">');
    htp.p ('        <label for="yk-default-lwd">Default Last Working Day</label>');
    htp.p ('        <div class="yk-date-wrap">');
    htp.p ('          <input type="text" id="yk-default-lwd" class="yk-control yk-date-inp" value="' || v_today_dmy || '" placeholder="DD-MON-YYYY" maxlength="11" autocomplete="off" />');
    htp.p ('          <button type="button" class="yk-date-btn" tabindex="-1" title="Pick date">&#128197;</button>');
    htp.p ('          <input type="date" class="yk-date-native" tabindex="-1" aria-hidden="true" value="' || v_today_iso || '" />');
    htp.p ('        </div>');
    htp.p ('      </div>');

    /* 5. Optional Separation / Ended Status */
    htp.p ('      <div class="yk-field">');
    htp.p ('        <label for="yk-ended-status">Separation Type (Optional)</label>');
    htp.p ('        <select id="yk-ended-status" class="yk-control">');
    htp.p ('          <option value="">-- Optional --</option>');
    htp.p ('          <option value="R">R - Resigned</option>');
    htp.p ('          <option value="T">T - Terminated</option>');
    htp.p ('          <option value="L">L - Left</option>');
    htp.p ('          <option value="O">O - Other</option>');
    htp.p ('        </select>');
    htp.p ('      </div>');

    /* 6. Action Buttons */
    htp.p ('      <div class="yk-field yk-field-btn">');
    htp.p ('        <label>&nbsp;</label>');
    htp.p ('        <div class="yk-filter-actions">');
    htp.p ('          <button type="button" id="yk-btn-load-active" class="yk-btn yk-btn-primary yk-btn-grow">Load Active Employees</button>');
    htp.p ('          <button type="button" id="yk-btn-reset-filters" class="yk-btn yk-btn-ghost" title="Clear Department, Designation, Employee &amp; Separation filters">Reset</button>');
    htp.p ('        </div>');
    htp.p ('      </div>');

    htp.p ('    </div>');
    htp.p ('  </div>');

    /* ---- Tabs Navigation ---- */
    htp.p (q'[
  <div class="yk-tabs" role="tablist">
    <button type="button" class="yk-tab active" data-tab="select" role="tab">
      1. Select Active Employees
      <span class="yk-tab-badge" id="yk-tab-cnt-select">0</span>
    </button>
    <button type="button" class="yk-tab" data-tab="queue" role="tab">
      2. Service Benefit Queue &amp; Apply
      <span class="yk-tab-badge" id="yk-tab-cnt-queue">0</span>
    </button>
    <button type="button" class="yk-tab" data-tab="benefits" role="tab">
      3. Processed Benefits (TEMP / FINAL / PAID)
      <span class="yk-tab-badge" id="yk-tab-cnt-benefits">0</span>
    </button>
  </div>
]');

    /* ---- TAB 1: Select Active Employees (Auto-Check & Save) ---- */
    htp.p (q'[
  <section class="yk-panel active" id="yk-panel-select">
    <div class="yk-toolbar">
      <div class="yk-toolbar-left">
        <input type="text" id="yk-sel-search" class="yk-control yk-search" placeholder="Search card no, name, designation..." />
        <select id="yk-sel-filter" class="yk-control yk-select-sm">
          <option value="ALL">All Status</option>
          <option value="SELECTABLE">All Eligible (SB / Notice)</option>
          <option value="ELIGIBLE">SB + Notice Pay (3+ Mon)</option>
          <option value="NOTICE_ONLY">Notice Pay Only (&lt; 3 Mon)</option>
          <option value="IN_QUEUE">Already in Queue / Final</option>
          <option value="INELIGIBLE">Not Eligible</option>
        </select>
        <div class="yk-summary-pills" id="yk-sel-pills"></div>
      </div>
      <div class="yk-toolbar-right">
        <span class="yk-sel-counter">Selected: <strong id="yk-sel-count">0</strong> &bull; Opt 1: <strong id="yk-sel-payable">0</strong> &bull; Opt 2: <strong id="yk-sel-payable-opt2">0</strong> &bull; Notice Pay: <strong id="yk-sel-payable-notice">0</strong></span>
        <button type="button" id="yk-btn-save-queue" class="yk-btn yk-btn-success" disabled>
          Auto-Check &amp; Save to Queue
        </button>
      </div>
    </div>
    <div class="yk-table-wrap">
      <table class="yk-table" id="yk-tbl-select">
        <thead>
          <tr>
            <th style="width:38px;"><input type="checkbox" id="yk-sel-chk-all" title="Select all eligible" /></th>
            <th style="width:42px;">SL</th>
            <th style="width:84px;">Card No</th>
            <th>Employee / Designation</th>
            <th>Section</th>
            <th style="width:94px;">Joining Date</th>
            <th style="width:132px;">Last Working Day</th>
            <th style="width:64px;">Service</th>
            <th style="width:80px;">Basic</th>
            <th style="width:62px;">Days/Yr</th>
            <th style="width:92px;">Opt 1 Payable</th>
            <th style="width:92px;">Opt 2 Payable</th>
            <th style="width:96px;">Notice Pay (2M)</th>
            <th style="width:152px;">Auto-Check</th>
            <th style="width:140px;">Remarks</th>
          </tr>
        </thead>
        <tbody id="yk-tbody-select">
          <tr><td colspan="15" class="yk-empty">Select a <strong>Department / Section</strong>, <strong>Designation</strong>, or <strong>Active Employee</strong> above and click <strong>Load Active Employees</strong>.</td></tr>
        </tbody>
      </table>
    </div>
  </section>
]');

    /* ---- TAB 2: Queue Management & Apply Benefit ---- */
    htp.p (q'[
  <section class="yk-panel" id="yk-panel-queue">
    <div class="yk-toolbar">
      <div class="yk-toolbar-left">
        <input type="text" id="yk-q-search" class="yk-control yk-search" placeholder="Search queued employees..." />
        <select id="yk-q-status" class="yk-control yk-select-sm">
          <option value="ACTIVE_QUEUE">Pending + Calculated</option>
          <option value="PENDING">Pending Only</option>
          <option value="CALCULATED">Calculated Only</option>
          <option value="ENDED">Ended Only</option>
          <option value="ALL">All Queue History</option>
        </select>
        <span class="yk-sel-counter">Checked: <strong id="yk-q-count">0</strong> &bull; Opt 1: <strong id="yk-q-payable">0</strong> &bull; Opt 2: <strong id="yk-q-payable-opt2">0</strong> &bull; Notice Pay: <strong id="yk-q-payable-notice">0</strong></span>
      </div>
      <div class="yk-toolbar-right">
        <button type="button" id="yk-btn-apply-temp" class="yk-btn yk-btn-warning" disabled>
          Calculate TEMP (All Options)
        </button>
        <button type="button" id="yk-btn-apply-final" class="yk-btn yk-btn-primary" disabled>
          Final Submit (All Options)
        </button>
      </div>
    </div>
    <div class="yk-table-wrap">
      <table class="yk-table" id="yk-tbl-queue">
        <thead>
          <tr>
            <th style="width:38px;"><input type="checkbox" id="yk-q-chk-all" title="Select all pending queue rows" /></th>
            <th style="width:42px;">SL</th>
            <th style="width:82px;">Card No</th>
            <th>Employee / Designation</th>
            <th>Section</th>
            <th style="width:92px;">Joining Date</th>
            <th style="width:130px;">Last Working Day</th>
            <th style="width:64px;">Service</th>
            <th style="width:80px;">Basic</th>
            <th style="width:90px;">Opt 1 Payable</th>
            <th style="width:90px;">Opt 2 Payable</th>
            <th style="width:94px;">Notice Pay (2M)</th>
            <th style="width:76px;">Sep. Type</th>
            <th style="width:108px;">Queue Status</th>
            <th style="width:130px;">Remarks</th>
            <th style="width:165px;">Actions</th>
          </tr>
        </thead>
        <tbody id="yk-tbody-queue">
          <tr><td colspan="16" class="yk-empty">Loading Service Benefit Queue...</td></tr>
        </tbody>
      </table>
    </div>
  </section>
]');

    /* ---- TAB 3: Processed Benefits (TEMP / FINAL / PAID) ---- */
    htp.p (q'[
  <section class="yk-panel" id="yk-panel-benefits">
    <div class="yk-toolbar">
      <div class="yk-toolbar-left">
        <input type="text" id="yk-b-search" class="yk-control yk-search" placeholder="Search processed records..." />
        <div class="yk-chip-group" id="yk-b-chips">
          <button type="button" class="yk-chip active" data-bfilter="ALL">All</button>
          <button type="button" class="yk-chip" data-bfilter="TEMP">TEMP</button>
          <button type="button" class="yk-chip" data-bfilter="FINAL">FINAL (Unpaid)</button>
          <button type="button" class="yk-chip" data-bfilter="PAID">PAID</button>
        </div>
      </div>
      <div class="yk-toolbar-right">
        <button type="button" id="yk-btn-clear-temp" class="yk-btn yk-btn-danger-outline">
          Clear All TEMP
        </button>
      </div>
    </div>
    <div class="yk-table-wrap">
      <table class="yk-table" id="yk-tbl-benefits">
        <thead>
          <tr>
            <th style="width:40px;">SL</th>
            <th style="width:72px;">Type</th>
            <th style="width:80px;">Status</th>
            <th style="width:82px;">Card No</th>
            <th>Employee / Designation</th>
            <th>Section</th>
            <th style="width:92px;">Joining Date</th>
            <th style="width:92px;">Last Working Day</th>
            <th style="width:62px;">Service</th>
            <th style="width:80px;">Basic</th>
            <th style="width:58px;">Days/Yr</th>
            <th style="width:86px;">Opt 1 Total</th>
            <th style="width:88px;">Opt 1 Payable</th>
            <th style="width:86px;">Opt 2 Total</th>
            <th style="width:88px;">Opt 2 Payable</th>
            <th style="width:86px;">Notice Total</th>
            <th style="width:90px;">Notice Net Pay</th>
            <th style="width:92px;">Paid Date</th>
            <th style="width:165px;">Actions</th>
          </tr>
        </thead>
        <tbody id="yk-tbody-benefits">
          <tr><td colspan="19" class="yk-empty">Loading processed Service Benefit &amp; Notice Pay records...</td></tr>
        </tbody>
      </table>
    </div>
  </section>
]');

    /* ---- Reusable Confirmation & Mark-Paid Modal ---- */
    htp.p (q'[
  <div id="yk-modal-backdrop" class="yk-modal-backdrop" hidden>
    <div class="yk-modal" role="dialog" aria-modal="true" aria-labelledby="yk-modal-title">
      <div class="yk-modal-head">
        <h3 id="yk-modal-title">Confirm Action</h3>
        <button type="button" class="yk-modal-close" id="yk-modal-close">&times;</button>
      </div>
      <div class="yk-modal-body" id="yk-modal-body"></div>
      <div class="yk-modal-foot">
        <button type="button" class="yk-btn yk-btn-ghost" id="yk-modal-cancel">Cancel</button>
        <button type="button" class="yk-btn yk-btn-primary" id="yk-modal-confirm">Confirm</button>
      </div>
    </div>
  </div>
]');

    htp.p ('</div>');
END;
