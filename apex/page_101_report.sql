/* ============================================================================
   apex/page_101_report.sql
   Standalone Oracle APEX Page 101 — PL/SQL Dynamic Content Report Source
   (Kept separate from HRM.PKG_SERVICE_BENEFIT so CSS, print layout, column
    widths, headers, and signatures can be edited directly in APEX Page 101
    without modifying or recompiling the database package.)

   Required Page 101 Items:
     :P101_RECORD_TYPE  ('FINAL', 'TEMP', or 'ELIGIBLE')
     :P101_DPT_ID       (Optional Section ID)
     :P101_FROM_DATE    (Optional Date, DD-MON-YYYY)
     :P101_TO_DATE      (Optional Date, DD-MON-YYYY)
     :P101_EMP_ID       (Optional Employee ID)
   ============================================================================ */

DECLARE
    c_company_name      CONSTANT VARCHAR2 (100) := 'Y. K. Knitwear Limited';
    c_rows_per_page     CONSTANT PLS_INTEGER := 11; -- 11 rows per A4 landscape page (fits TOTAL + signatures cleanly)

    v_from_date         DATE := TO_DATE (:P101_FROM_DATE, 'DD-MON-YYYY');
    v_to_date           DATE := TO_DATE (:P101_TO_DATE, 'DD-MON-YYYY');
    v_dpt_id            NUMBER := :P101_DPT_ID;
    v_emp_id            NUMBER := :P101_EMP_ID;
    v_mode              VARCHAR2 (20) := UPPER (NVL (:P101_RECORD_TYPE, 'FINAL'));

    v_period_label      VARCHAR2 (100);
    v_section_count     PLS_INTEGER := 0;
    v_global_page_cnt   PLS_INTEGER := 0;

    TYPE t_emp_rec IS RECORD (
        EMP_CODE           VARCHAR2 (200),
        EMP_NAME           VARCHAR2 (1000),
        DESIG_NAME         VARCHAR2 (1000),
        JOINING_DATE       DATE,
        LAST_WORKING_DAY   DATE,
        SERVICE_MONTHS     NUMBER,
        SERVICE_YEARS      NUMBER,
        AGROSS             NUMBER,
        ABASIC             NUMBER,
        DAILY_WAGES_RATE   NUMBER,
        ENTITLED_DAYS      NUMBER,
        TOTAL_BENEFIT      NUMBER,
        STAMP_AMT          NUMBER,
        PAYABLE_AMT        NUMBER
    );

    TYPE t_emp_tab IS TABLE OF t_emp_rec INDEX BY PLS_INTEGER;

    v_emps              t_emp_tab;
    v_idx               PLS_INTEGER;

    PROCEDURE open_page_sheet (
        p_sec_name      IN VARCHAR2,
        p_is_first      IN BOOLEAN,
        p_page_no       IN PLS_INTEGER,
        p_total_pages   IN PLS_INTEGER)
    IS
    BEGIN
        IF p_is_first
        THEN
            htp.p ('<div class="sb-sheet">');
        ELSE
            htp.p ('<div class="sb-sheet sb-sheet-break">');
        END IF;

        IF v_mode = 'TEMP'
        THEN
            htp.p ('  <div class="sb-temp-note">*** TEMPORARY / TEST CALCULATION — NOT FINAL SUBMITTED ***</div>');
        END IF;

        htp.p ('  <div class="sb-header">');
        htp.p ('    <div class="sb-company">' || htf.escape_sc (c_company_name) || '</div>');
        htp.p ('    <div class="sb-title">Service Benefit Sheet</div>');
        htp.p ('    <div class="sb-period">' || htf.escape_sc (v_period_label) || '</div>');
        htp.p ('  </div>');
        htp.p ('  <div class="sb-section-bar">');
        htp.p ('    <div class="sb-section-label">Section : ' || htf.escape_sc (NVL (p_sec_name, 'N/A')) || '</div>');
        IF p_total_pages > 1
        THEN
            htp.p ('    <div class="sb-page-no">Page ' || p_page_no || ' of ' || p_total_pages || '</div>');
        END IF;
        htp.p ('  </div>');

        htp.p (q'[
  <table class="sb-table">
    <colgroup>
      <col style="width:3%;" />
      <col style="width:5.5%;" />
      <col style="width:16%;" />
      <col style="width:7.5%;" />
      <col style="width:7.5%;" />
      <col style="width:7%;" />
      <col style="width:6.5%;" />
      <col style="width:6.5%;" />
      <col style="width:7.5%;" />
      <col style="width:6%;" />
      <col style="width:7.5%;" />
      <col style="width:4%;" />
      <col style="width:7.5%;" />
      <col style="width:8%;" />
    </colgroup>
    <thead>
      <tr>
        <th>SL</th>
        <th>Card No</th>
        <th>Name<br/>Designation</th>
        <th>Joining Date</th>
        <th>Last Working<br/>Day</th>
        <th>Service<br/>Length<br/>(Completed<br/>Years)</th>
        <th>Gross Salary</th>
        <th>Basic Salary</th>
        <th>Daily Wages Rate<br/>(Basic &divide; 30)</th>
        <th>Entitled<br/>Days / Year</th>
        <th>Total Service<br/>Benefit</th>
        <th>Stamp</th>
        <th>Payable<br/>Amount</th>
        <th class="sb-sig-cell">Signature</th>
      </tr>
    </thead>
    <tbody>
]');
    END open_page_sheet;

    PROCEDURE print_row (
        p_sl               IN NUMBER,
        p_emp_code         IN VARCHAR2,
        p_emp_name         IN VARCHAR2,
        p_desig_name       IN VARCHAR2,
        p_joining_date     IN DATE,
        p_lwd              IN DATE,
        p_service_months   IN NUMBER,
        p_service_years    IN NUMBER,
        p_agross           IN NUMBER,
        p_abasic           IN NUMBER,
        p_daily_rate       IN NUMBER,
        p_entitled_days    IN NUMBER,
        p_total_benefit    IN NUMBER,
        p_stamp_amt        IN NUMBER,
        p_payable_amt      IN NUMBER)
    IS
    BEGIN
        htp.p ('      <tr>');
        htp.p ('        <td class="sb-bold">' || p_sl || '</td>');
        htp.p ('        <td class="sb-bold">' || htf.escape_sc (p_emp_code) || '</td>');
        IF p_desig_name IS NOT NULL
        THEN
            htp.p ('        <td class="sb-name-cell">'
                   || '<div class="sb-name-top">' || htf.escape_sc (p_emp_name) || '</div>'
                   || '<div class="sb-desig-bot">' || htf.escape_sc (p_desig_name) || '</div>'
                   || '</td>');
        ELSE
            htp.p ('        <td class="sb-left">' || htf.escape_sc (p_emp_name) || '</td>');
        END IF;
        htp.p ('        <td>' || TO_CHAR (p_joining_date, 'DD-MON-YYYY') || '</td>');
        htp.p ('        <td>' || TO_CHAR (p_lwd, 'DD-MON-YYYY') || '</td>');
        htp.p ('        <td>'
               || CASE
                      WHEN p_service_years >= 1 THEN TO_CHAR (p_service_years)
                      ELSE '1<br/><span style="font-size:10px;">(' || p_service_months || ' Mon)</span>'
                  END
               || '</td>');
        htp.p ('        <td>' || TO_CHAR (p_agross, 'FM999,999,990') || '</td>');
        htp.p ('        <td>' || TO_CHAR (p_abasic, 'FM999,999,990') || '</td>');
        htp.p ('        <td>' || TO_CHAR (p_daily_rate, 'FM999,999,990.00') || '</td>');
        htp.p ('        <td>' || p_entitled_days || '</td>');
        htp.p ('        <td class="sb-bold">' || TO_CHAR (p_total_benefit, 'FM999,999,990') || '</td>');
        htp.p ('        <td>' || TO_CHAR (p_stamp_amt, 'FM999,999,990') || '</td>');
        htp.p ('        <td class="sb-bold">' || TO_CHAR (p_payable_amt, 'FM999,999,990') || '</td>');
        htp.p ('        <td></td>');
        htp.p ('      </tr>');
    END print_row;

    PROCEDURE close_page_sheet (
        p_is_last_page    IN BOOLEAN,
        p_total_benefit   IN NUMBER,
        p_total_payable   IN NUMBER)
    IS
    BEGIN
        IF p_is_last_page
        THEN
            htp.p ('      <tr class="sb-total-row">');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td>TOTAL</td>');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td></td>');
            htp.p ('        <td>' || TO_CHAR (p_total_benefit, 'FM999,999,990') || '</td>');
            htp.p ('        <td></td>');
            htp.p ('        <td>' || TO_CHAR (p_total_payable, 'FM999,999,990') || '</td>');
            htp.p ('        <td></td>');
            htp.p ('      </tr>');
        END IF;

        htp.p (q'[
    </tbody>
  </table>
  <div class="sb-footer">
    <div class="sb-sig-block"><div class="sb-sig-line">Prepared by</div></div>
    <div class="sb-sig-block"><div class="sb-sig-line">Checked by</div></div>
    <div class="sb-sig-block"><div class="sb-sig-line">Manager Accounts</div></div>
    <div class="sb-sig-block"><div class="sb-sig-line">Managing Director</div></div>
  </div>
</div>
]');
    END close_page_sheet;

    PROCEDURE render_section_pages (
        p_sec_name   IN VARCHAR2,
        p_emps       IN t_emp_tab)
    IS
        v_emp_cnt         PLS_INTEGER := p_emps.COUNT;
        v_total_pages     PLS_INTEGER;
        v_start_idx       PLS_INTEGER;
        v_end_idx         PLS_INTEGER;
        v_sec_total_ben   NUMBER := 0;
        v_sec_total_pay   NUMBER := 0;
    BEGIN
        IF v_emp_cnt = 0
        THEN
            RETURN;
        END IF;

        FOR i IN 1 .. v_emp_cnt
        LOOP
            v_sec_total_ben := v_sec_total_ben + NVL (p_emps (i).TOTAL_BENEFIT, 0);
            v_sec_total_pay := v_sec_total_pay + NVL (p_emps (i).PAYABLE_AMT, 0);
        END LOOP;

        v_total_pages := CEIL (v_emp_cnt / c_rows_per_page);

        FOR p IN 1 .. v_total_pages
        LOOP
            v_global_page_cnt := v_global_page_cnt + 1;
            v_start_idx       := (p - 1) * c_rows_per_page + 1;
            v_end_idx         := LEAST (p * c_rows_per_page, v_emp_cnt);

            open_page_sheet (
                p_sec_name    => p_sec_name,
                p_is_first    => (v_global_page_cnt = 1),
                p_page_no     => p,
                p_total_pages => v_total_pages);

            FOR i IN v_start_idx .. v_end_idx
            LOOP
                print_row (
                    i,
                    p_emps (i).EMP_CODE,
                    p_emps (i).EMP_NAME,
                    p_emps (i).DESIG_NAME,
                    p_emps (i).JOINING_DATE,
                    p_emps (i).LAST_WORKING_DAY,
                    p_emps (i).SERVICE_MONTHS,
                    p_emps (i).SERVICE_YEARS,
                    p_emps (i).AGROSS,
                    p_emps (i).ABASIC,
                    p_emps (i).DAILY_WAGES_RATE,
                    p_emps (i).ENTITLED_DAYS,
                    p_emps (i).TOTAL_BENEFIT,
                    p_emps (i).STAMP_AMT,
                    p_emps (i).PAYABLE_AMT);
            END LOOP;

            close_page_sheet (
                p_is_last_page  => (p = v_total_pages),
                p_total_benefit => v_sec_total_ben,
                p_total_payable => v_sec_total_pay);
        END LOOP;
    END render_section_pages;
BEGIN
    IF v_from_date IS NOT NULL AND v_to_date IS NOT NULL AND TRUNC (v_from_date) != TRUNC (v_to_date)
    THEN
        v_period_label :=
            'Period : ' || TO_CHAR (v_from_date, 'DD-MON-YYYY') || ' to ' || TO_CHAR (v_to_date, 'DD-MON-YYYY');
    ELSE
        v_period_label :=
            'Period : As on ' || TO_CHAR (COALESCE (v_to_date, v_from_date, SYSDATE), 'DD-MON-YYYY');
    END IF;

    /* ---- Editable CSS (modify styles freely here in APEX Page 101) ---- */
    htp.p (q'[
<style id="sb-report-style">
  .sb-toolbar { margin: 0 0 14px 0; display: flex; gap: 10px; align-items: center; }
  .sb-btn-print { background: #1d4ed8; color: #fff; border: none; padding: 7px 16px; font-size: 13px; font-weight: 600; border-radius: 4px; cursor: pointer; }
  .sb-btn-print:hover { background: #1e40af; }
  .sb-btn-preview { background: #0f766e; color: #fff; border: none; padding: 7px 16px; font-size: 13px; font-weight: 600; border-radius: 4px; cursor: pointer; }
  .sb-btn-preview:hover { background: #115e59; }
  .sb-badge-temp { background: #fef3c7; color: #92400e; border: 1px solid #f59e0b; padding: 4px 10px; font-size: 12px; font-weight: 700; border-radius: 4px; }
  .sb-temp-note { text-align: center; color: #b45309; font-size: 11.5px; font-weight: 700; margin-bottom: 4px; letter-spacing: 0.4px; break-after: avoid; page-break-after: avoid; }
  .sb-sheet { font-family: Arial, Helvetica, sans-serif; color: #000; background: #fff; padding: 14px 18px; margin-bottom: 24px; display: flex; flex-direction: column; min-height: 186mm; box-sizing: border-box; }
  .sb-sheet-break { page-break-before: always; break-before: page; }
  .sb-header { text-align: center; margin-bottom: 6px; line-height: 1.25; break-after: avoid; page-break-after: avoid; }
  .sb-company { font-size: 15px; font-weight: 700; }
  .sb-title { font-size: 14px; font-weight: 700; }
  .sb-period { font-size: 12.5px; font-weight: 700; }
  .sb-section-bar { display: flex; justify-content: space-between; align-items: baseline; margin: 4px 0 6px 0; break-after: avoid; page-break-after: avoid; }
  .sb-section-label { font-size: 12.5px; font-weight: 700; margin-left: 20px; }
  .sb-page-no { font-size: 11px; font-weight: 700; color: #222; }
  .sb-table { width: 100%; flex: 0 0 auto; table-layout: fixed; border-collapse: separate; border-spacing: 0; border: none; empty-cells: show; font-size: 11px; box-sizing: border-box; }
  .sb-table thead { display: table-header-group; }
  .sb-table tbody { display: table-row-group; }
  .sb-table tr { break-inside: avoid; page-break-inside: avoid; }
  .sb-table th, .sb-table td { padding: 4px 3px; vertical-align: middle; box-sizing: border-box; word-wrap: break-word; overflow-wrap: break-word; }
  .sb-table thead th { border-top: 1.5px solid #000; border-bottom: 1.5px solid #000; border-right: 1px solid #000; border-left: none; font-weight: 700; text-align: center; background: #fff; line-height: 1.2; }
  .sb-table thead th:first-child { border-left: 1.5px solid #000; }
  .sb-table thead th:last-child { border-right: 1.5px solid #000; }
  .sb-table tbody td { border-top: none; border-bottom: 1px solid #000; border-right: 1px solid #000; border-left: none; text-align: center; height: 46px; background: #fff; }
  .sb-table tbody td:first-child { border-left: 1.5px solid #000; }
  .sb-table tbody td:last-child { border-right: 1.5px solid #000; }
  .sb-table tbody tr:last-child td { border-bottom: 1.5px solid #000; }
  .sb-table tbody td.sb-left { text-align: left; padding-left: 6px; }
  .sb-table tbody td.sb-name-cell { text-align: left; padding: 0; vertical-align: middle; }
  .sb-name-top { padding: 5px 6px; border-bottom: 1px solid #000; line-height: 1.2; }
  .sb-desig-bot { padding: 5px 6px; line-height: 1.2; }
  .sb-table tbody td.sb-bold { font-weight: 700; }
  .sb-table tbody tr.sb-total-row td { border-top: 1px solid #000; border-bottom: 1.5px solid #000; font-weight: 700; height: 26px; }
  .sb-footer { display: flex; justify-content: space-between; flex-shrink: 0; margin: auto 32px 4px 32px; padding-top: 28px; page-break-inside: avoid; break-inside: avoid; }
  .sb-sig-block { width: 150px; text-align: left; }
  .sb-sig-line { border-top: 1px solid #000; padding-top: 4px; font-size: 11.5px; font-weight: 700; }
  .sb-empty { padding: 28px; text-align: center; font-family: Arial, sans-serif; color: #555; border: 1px dashed #bbb; background: #fafafa; }
  @media print {
    @page { size: A4 landscape; margin: 6mm 8mm; }
    html, body { margin: 0 !important; padding: 0 !important; width: 100% !important; height: auto !important; overflow: visible !important; background: #fff !important; -webkit-print-color-adjust: exact; print-color-adjust: exact; }
    .no-print, .t-Header, .t-Body-nav, .t-Footer, .t-BreadcrumbRegion, .t-Region-header { display: none !important; }
    .t-PageBody, .t-Body, .t-Body-main, .t-Body-content, .t-Body-contentInner, .t-Region, .t-Region-bodyWrap, .t-Region-body, #sb-print-area { display: block !important; position: static !important; margin: 0 !important; padding: 0 !important; width: 100% !important; max-width: none !important; height: auto !important; min-height: 0 !important; overflow: visible !important; border: none !important; box-shadow: none !important; background: #fff !important; }
    .sb-sheet { display: flex !important; flex-direction: column !important; padding: 0 !important; margin: 0 !important; width: 100% !important; max-width: none !important; min-height: 186mm !important; height: auto !important; box-shadow: none !important; overflow: visible !important; }
    .sb-sheet-break { page-break-before: always; break-before: page; }
    .sb-header { margin-bottom: 3px; line-height: 1.2; }
    .sb-company { font-size: 14px; }
    .sb-title { font-size: 13px; }
    .sb-period { font-size: 12px; }
    .sb-section-bar { margin: 2px 0 4px 0; }
    .sb-section-label { font-size: 12px; }
    .sb-table { width: 100% !important; font-size: 10.5px; }
    .sb-table th, .sb-table td { padding: 3.5px 3px; }
    .sb-table tbody td { height: 44px; }
    .sb-name-top, .sb-desig-bot { padding: 4.5px 5px; line-height: 1.18; }
    .sb-table tbody tr.sb-total-row td { height: 24px; }
    .sb-footer { margin: auto 30px 0 30px; padding-top: 24px; }
  }
</style>
]');

    /* ---- Print Preview & Print Script ---- */
    htp.p (q'[
<script>
  function sbOpenPrintPreview(autoPrint) {
    var area = document.getElementById("sb-print-area");
    var styleEl = document.getElementById("sb-report-style");
    if (!area) { window.print(); return; }
    var w = window.open("", "_blank", "width=1200,height=800");
    if (!w) { window.print(); return; }
    w.document.open();
    w.document.write("<!DOCTYPE html><html><head><meta charset=\"UTF-8\"><title>Service Benefit Sheet - Print Preview</title>");
    if (styleEl) { w.document.write("<style>" + styleEl.innerHTML + "</style>"); }
    w.document.write("<style>@media screen{body{margin:16px;background:#e5e7eb;} .sb-sheet{box-shadow:0 2px 8px rgba(0,0,0,0.12);max-width:1120px;margin:0 auto 24px auto;padding:18px 22px;} .sb-pv-bar{max-width:1120px;margin:0 auto 12px auto;display:flex;gap:8px;}}</style>");
    w.document.write("</head><body>");
    w.document.write("<div class=\"sb-pv-bar no-print\"><button type=\"button\" class=\"sb-btn-print\" onclick=\"window.print();\">Print Now</button><button type=\"button\" class=\"sb-btn-preview\" onclick=\"window.close();\">Close</button></div>");
    w.document.write("<div id=\"sb-print-area\">" + area.innerHTML + "</div>");
    w.document.write("</body></html>");
    w.document.close();
    if (autoPrint) { w.focus(); setTimeout(function(){ w.print(); }, 300); }
  }
</script>
]');

    htp.p ('<div class="sb-toolbar no-print">');
    htp.p ('  <button type="button" class="sb-btn-preview" onclick="sbOpenPrintPreview(false);">Print Preview</button>');
    htp.p ('  <button type="button" class="sb-btn-print" onclick="sbOpenPrintPreview(true);">Print Service Benefit Sheet</button>');
    IF v_mode = 'TEMP'
    THEN
        htp.p ('  <span class="sb-badge-temp">TEMPORARY / TEST CALCULATION</span>');
    ELSIF v_mode = 'ELIGIBLE'
    THEN
        htp.p ('  <span class="sb-badge-temp">PREVIEW (Active Service Benefit Queue — Not Yet Final Submitted)</span>');
    END IF;
    htp.p ('</div>');
    htp.p ('<div id="sb-print-area">');

    IF v_mode = 'ELIGIBLE'
    THEN
        FOR sec IN (
            SELECT DISTINCT DPT_ID, NVL (SEC_NAME, 'N/A') AS SEC_NAME
              FROM HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE
             WHERE SERVICE_MONTHS >= 3
               AND (v_from_date IS NULL OR TRUNC (LAST_WORKING_DAY) >= TRUNC (v_from_date))
               AND (v_to_date IS NULL OR TRUNC (LAST_WORKING_DAY) <= TRUNC (v_to_date))
               AND (v_dpt_id IS NULL OR DPT_ID = v_dpt_id)
               AND (v_emp_id IS NULL OR EMP_ID = v_emp_id)
             ORDER BY NVL (SEC_NAME, 'N/A')
        )
        LOOP
            v_section_count := v_section_count + 1;
            v_emps.DELETE;
            v_idx := 0;

            FOR emp IN (
                SELECT EMP_CODE,
                       EMP_NAME,
                       DESIG_NAME,
                       JOINING_DATE,
                       LAST_WORKING_DAY,
                       SERVICE_MONTHS,
                       SERVICE_YEARS,
                       AGROSS,
                       ABASIC,
                       DAILY_WAGES_RATE,
                       ENTITLED_DAYS,
                       TOTAL_BENEFIT,
                       STAMP_AMT,
                       PAYABLE_AMT
                  FROM HRM.V_EMP_SERVICE_BENEFIT_ELIGIBLE
                 WHERE SERVICE_MONTHS >= 3
                   AND NVL (DPT_ID, -1) = NVL (sec.DPT_ID, -1)
                   AND (v_from_date IS NULL OR TRUNC (LAST_WORKING_DAY) >= TRUNC (v_from_date))
                   AND (v_to_date IS NULL OR TRUNC (LAST_WORKING_DAY) <= TRUNC (v_to_date))
                   AND (v_emp_id IS NULL OR EMP_ID = v_emp_id)
                 ORDER BY LAST_WORKING_DAY ASC, EMP_CODE ASC
            )
            LOOP
                v_idx                           := v_idx + 1;
                v_emps (v_idx).EMP_CODE         := emp.EMP_CODE;
                v_emps (v_idx).EMP_NAME         := emp.EMP_NAME;
                v_emps (v_idx).DESIG_NAME       := emp.DESIG_NAME;
                v_emps (v_idx).JOINING_DATE     := emp.JOINING_DATE;
                v_emps (v_idx).LAST_WORKING_DAY := emp.LAST_WORKING_DAY;
                v_emps (v_idx).SERVICE_MONTHS   := emp.SERVICE_MONTHS;
                v_emps (v_idx).SERVICE_YEARS    := emp.SERVICE_YEARS;
                v_emps (v_idx).AGROSS           := emp.AGROSS;
                v_emps (v_idx).ABASIC           := emp.ABASIC;
                v_emps (v_idx).DAILY_WAGES_RATE := emp.DAILY_WAGES_RATE;
                v_emps (v_idx).ENTITLED_DAYS    := emp.ENTITLED_DAYS;
                v_emps (v_idx).TOTAL_BENEFIT    := emp.TOTAL_BENEFIT;
                v_emps (v_idx).STAMP_AMT        := emp.STAMP_AMT;
                v_emps (v_idx).PAYABLE_AMT      := emp.PAYABLE_AMT;
            END LOOP;

            render_section_pages (sec.SEC_NAME, v_emps);
        END LOOP;
    ELSE
        -- Renders FINAL (official final submitted) or TEMP (test calculations)
        FOR sec IN (
            SELECT DISTINCT DPT_ID, NVL (SEC_NAME, 'N/A') AS SEC_NAME
              FROM HRM.V_EMP_SERVICE_BENEFIT
             WHERE RECORD_TYPE = v_mode
               AND SERVICE_MONTHS >= 3
               AND (v_from_date IS NULL OR TRUNC (LAST_WORKING_DAY) >= TRUNC (v_from_date))
               AND (v_to_date IS NULL OR TRUNC (LAST_WORKING_DAY) <= TRUNC (v_to_date))
               AND (v_dpt_id IS NULL OR DPT_ID = v_dpt_id)
               AND (v_emp_id IS NULL OR EMP_ID = v_emp_id)
             ORDER BY NVL (SEC_NAME, 'N/A')
        )
        LOOP
            v_section_count := v_section_count + 1;
            v_emps.DELETE;
            v_idx := 0;

            FOR emp IN (
                SELECT EMP_CODE,
                       EMP_NAME,
                       DESIG_NAME,
                       JOINING_DATE,
                       LAST_WORKING_DAY,
                       SERVICE_MONTHS,
                       SERVICE_YEARS,
                       AGROSS,
                       ABASIC,
                       DAILY_WAGES_RATE,
                       ENTITLED_DAYS,
                       TOTAL_BENEFIT,
                       STAMP_AMT,
                       PAYABLE_AMT
                  FROM HRM.V_EMP_SERVICE_BENEFIT
                 WHERE RECORD_TYPE = v_mode
                   AND SERVICE_MONTHS >= 3
                   AND NVL (DPT_ID, -1) = NVL (sec.DPT_ID, -1)
                   AND (v_from_date IS NULL OR TRUNC (LAST_WORKING_DAY) >= TRUNC (v_from_date))
                   AND (v_to_date IS NULL OR TRUNC (LAST_WORKING_DAY) <= TRUNC (v_to_date))
                   AND (v_emp_id IS NULL OR EMP_ID = v_emp_id)
                 ORDER BY LAST_WORKING_DAY ASC, EMP_CODE ASC
            )
            LOOP
                v_idx                           := v_idx + 1;
                v_emps (v_idx).EMP_CODE         := emp.EMP_CODE;
                v_emps (v_idx).EMP_NAME         := emp.EMP_NAME;
                v_emps (v_idx).DESIG_NAME       := emp.DESIG_NAME;
                v_emps (v_idx).JOINING_DATE     := emp.JOINING_DATE;
                v_emps (v_idx).LAST_WORKING_DAY := emp.LAST_WORKING_DAY;
                v_emps (v_idx).SERVICE_MONTHS   := emp.SERVICE_MONTHS;
                v_emps (v_idx).SERVICE_YEARS    := emp.SERVICE_YEARS;
                v_emps (v_idx).AGROSS           := emp.AGROSS;
                v_emps (v_idx).ABASIC           := emp.ABASIC;
                v_emps (v_idx).DAILY_WAGES_RATE := emp.DAILY_WAGES_RATE;
                v_emps (v_idx).ENTITLED_DAYS    := emp.ENTITLED_DAYS;
                v_emps (v_idx).TOTAL_BENEFIT    := emp.TOTAL_BENEFIT;
                v_emps (v_idx).STAMP_AMT        := emp.STAMP_AMT;
                v_emps (v_idx).PAYABLE_AMT      := emp.PAYABLE_AMT;
            END LOOP;

            render_section_pages (sec.SEC_NAME, v_emps);
        END LOOP;
    END IF;

    IF v_global_page_cnt = 0
    THEN
        htp.p ('<div class="sb-empty">No service benefit records found for the selected date range and filters.</div>');
    END IF;

    htp.p ('</div>');
END;
