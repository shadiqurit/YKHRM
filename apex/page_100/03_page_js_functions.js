/* Page 100 -> JavaScript -> Function and Global Variable Declaration */
window.YKSB = (function () {
  "use strict";
  var AJAX = "SB_PAGE100_AJAX";
  var S = { activeTab: "select", activeRows: [], queueRows: [], benefitRows: [], bFilter: "ALL", onConfirm: null };

  function $(id) { return document.getElementById(id); }
  function val(id) { var el = $(id); return el ? el.value : ""; }
  function txt(id, v) { var el = $(id); if (el) el.textContent = v; }
  function esc(v) {
    return v == null ? "" : String(v).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
  }
  function fmt(n) { var x = Number(n || 0); return isNaN(x) ? "0" : Math.round(x).toLocaleString(); }
  function fmtSvc(years, months) {
    var y = Number(years || 0), m = Number(months || 0);
    return y >= 1 ? (y + " Yr") : (m + " Mon");
  }
  function todayIso() {
    var d = new Date();
    return d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
  }
  function calcBenefit(joinIso, lwdIso, basic) {
    var b = Number(basic || 0);
    if (!joinIso || !lwdIso) {
      return { months: 0, years: 0, days: 0, opt1Total: 0, opt1Payable: 0, opt2Total: 0, opt2Payable: 0, dateErr: false };
    }
    var j = joinIso.split("-").map(Number), l = lwdIso.split("-").map(Number);
    if (l[0] < j[0] || (l[0] === j[0] && (l[1] < j[1] || (l[1] === j[1] && l[2] < j[2])))) {
      return { months: 0, years: 0, days: 0, opt1Total: 0, opt1Payable: 0, opt2Total: 0, opt2Payable: 0, dateErr: true };
    }
    var totalMonths = (l[0] - j[0]) * 12 + (l[1] - j[1]) - (l[2] < j[2] ? 1 : 0);
    var lastDayJ = new Date(j[0], j[1], 0).getDate();
    var lastDayL = new Date(l[0], l[1], 0).getDate();
    if (j[2] === lastDayJ && l[2] === lastDayL) {
      totalMonths = (l[0] - j[0]) * 12 + (l[1] - j[1]);
    }
    if (totalMonths < 0) totalMonths = 0;
    var y = Math.floor(totalMonths / 12);
    var days = y >= 10 ? 30 : y >= 4 ? 15 : (y >= 1 || totalMonths >= 3) ? 7 : 0;
    if (totalMonths < 3 || !days || b <= 0) {
      return { months: totalMonths, years: y, days: days, opt1Total: 0, opt1Payable: 0, opt2Total: 0, opt2Payable: 0, dateErr: false };
    }
    // 3 to 11 months: Option 1 treated as 1 year (7 days), Option 2 gets 1 month Basic Salary
    var opt1Tot = y === 0 ? Math.round(1 * (b / 30) * 7) : Math.round(y * (b / 30) * days);
    var opt2Tot = y === 0 ? Math.round(b) : Math.round(y * b);
    var opt1Pay = opt1Tot - (opt1Tot > 10 ? 10 : 0);
    var opt2Pay = opt2Tot - (opt2Tot > 10 ? 10 : 0);
    return { months: totalMonths, years: y, days: days, opt1Total: opt1Tot, opt1Payable: opt1Pay, opt2Total: opt2Tot, opt2Payable: opt2Pay, dateErr: false };
  }

  function toast(type, msg) {
    var w = $("yk-toast-wrap"); if (!w) return;
    var el = document.createElement("div");
    el.className = "yk-toast yk-toast-" + (type === "err" ? "err" : type === "warn" ? "warn" : "ok");
    el.innerHTML = "<div>" + msg + '</div><button type="button" class="yk-toast-close">&times;</button>';
    el.querySelector(".yk-toast-close").onclick = function () { el.remove(); };
    w.appendChild(el);
    setTimeout(function () { if (el.parentNode) el.remove(); }, 5500);
  }
  function openModal(o) {
    txt("yk-modal-title", o.title || "Confirm");
    $("yk-modal-body").innerHTML = o.body || "";
    var btn = $("yk-modal-confirm");
    btn.textContent = o.okText || "Confirm";
    btn.className = "yk-btn " + (o.okCls || "yk-btn-primary");
    S.onConfirm = o.onOk || null;
    $("yk-modal-backdrop").hidden = false;
  }
  function closeModal() { var b = $("yk-modal-backdrop"); if (b) b.hidden = true; S.onConfirm = null; }

  function ajax(data, onOk, onDone) {
    apex.server.process(AJAX, data, {
      dataType: "json",
      success: function (r) {
        if (!r) toast("err", "Empty server response.");
        else if (r.status === "ERROR") toast("err", esc(r.message || "Server error."));
        else if (onOk) onOk(r);
        if (onDone) onDone();
      },
      error: function (x, s, e) { toast("err", "AJAX Error: " + esc(e || s)); if (onDone) onDone(); }
    });
  }

  function switchTab(name) {
    S.activeTab = name;
    document.querySelectorAll("#yk-sb-app .yk-tab").forEach(function (t) { t.classList.toggle("active", t.dataset.tab === name); });
    document.querySelectorAll("#yk-sb-app .yk-panel").forEach(function (p) { p.classList.toggle("active", p.id === "yk-panel-" + name); });
  }

  function loadDashboard() {
    ajax({ x01: "LOAD_DASHBOARD", x02: val("yk-dpt-id"), x03: val("yk-emp-id") }, function (r) {
      var k = r.kpi || {};
      txt("yk-kpi-pending", fmt(k.pendingQueue));
      txt("yk-kpi-temp", fmt(k.tempCount));
      txt("yk-kpi-final", fmt(k.finalCount));
      txt("yk-kpi-paid", fmt(k.paidCount));
      txt("yk-kpi-payable", fmt(k.totalPayableFinal));
      txt("yk-kpi-payable-opt2", fmt(k.totalPayableFinalOpt2));
    });
  }

  function loadEmpLov(dptId) {
    var sel = $("yk-emp-id"); if (!sel) return;
    sel.disabled = true;
    sel.innerHTML = '<option value="">Loading active employees...</option>';
    ajax({ x01: "LOAD_EMP_LOV", x02: dptId || "" }, function (r) {
      var list = r.employees || [], h = '<option value="">-- All Active Employees (' + list.length + ') --</option>';
      list.forEach(function (e) {
        h += '<option value="' + esc(e.empId) + '">' + esc(e.empCode) + " - " + esc(e.empName) + (e.secName ? " [" + esc(e.secName) + "]" : "") + "</option>";
      });
      sel.innerHTML = h;
    }, function () { sel.disabled = false; });
  }

  /* ---- TAB 1: Active Employee Selector ---- */
  function loadActive() {
    var dpt = val("yk-dpt-id"), emp = val("yk-emp-id"), tb = $("yk-tbody-select");
    if (!dpt && !emp) {
      S.activeRows = [];
      if (tb) tb.innerHTML = '<tr><td colspan="14" class="yk-empty">Select a <strong>Department / Section</strong> or <strong>Active Employee</strong> above.</td></tr>';
      txt("yk-tab-cnt-select", "0");
      return updateSelSum();
    }
    if (tb) tb.innerHTML = '<tr><td colspan="14" class="yk-empty">Loading active employees &amp; running auto-check...</td></tr>';
    ajax({ x01: "LOAD_ACTIVE_EMPLOYEES", x02: dpt, x03: emp, x04: val("yk-default-lwd") || todayIso() }, function (r) {
      S.activeRows = r.rows || [];
      renderActive();
    });
  }

  function renderActive() {
    var tb = $("yk-tbody-select"); if (!tb) return;
    var q = val("yk-sel-search").trim().toLowerCase(), flt = val("yk-sel-filter") || "ALL";
    var ec = 0, qc = 0, ic = 0, list = [];
    S.activeRows.forEach(function (r) {
      if (r.checkState === "ELIGIBLE") ec++;
      else if (r.checkState === "IN_QUEUE" || r.checkState === "FINALIZED") qc++;
      else ic++;
      if (flt === "ELIGIBLE" && r.checkState !== "ELIGIBLE") return;
      if (flt === "IN_QUEUE" && r.checkState !== "IN_QUEUE" && r.checkState !== "FINALIZED") return;
      if (flt === "INELIGIBLE" && r.checkState !== "INELIGIBLE") return;
      if (q && (r.empCode + " " + r.empName + " " + (r.desigName || "") + " " + (r.secName || "")).toLowerCase().indexOf(q) < 0) return;
      list.push(r);
    });
    txt("yk-tab-cnt-select", String(ec));
    if ($("yk-sel-pills"))
      $("yk-sel-pills").innerHTML = '<span class="yk-badge yk-b-green">Eligible: ' + ec + '</span><span class="yk-badge yk-b-blue">In Queue/Final: ' + qc + '</span><span class="yk-badge yk-b-red">Not Eligible: ' + ic + "</span>";
    if (!list.length) {
      tb.innerHTML = '<tr><td colspan="14" class="yk-empty">No matching active employees found.</td></tr>';
      if ($("yk-sel-chk-all")) $("yk-sel-chk-all").checked = false;
      return updateSelSum();
    }
    var h = "";
    list.forEach(function (r, i) {
      var ok = r.checkState === "ELIGIBLE", locked = r.checkState === "IN_QUEUE" || r.checkState === "FINALIZED";
      var trCls = r.checkState === "INELIGIBLE" ? "yk-row-inelig" : locked ? "yk-row-queued" : "";
      var bCls = ok ? "yk-b-green" : r.checkState === "FINALIZED" ? "yk-b-indigo" : r.checkState === "IN_QUEUE" ? "yk-b-blue" : "yk-b-red";
      var daysDisp = String(r.entitledDays);
      h += '<tr class="' + trCls + '" data-emp-id="' + r.empId + '">' +
        '<td><input type="checkbox" class="yk-sel-chk" value="' + r.empId + '" data-payable="' + r.payableAmt + '" data-payable-opt2="' + (r.opt2PayableAmt || 0) + '"' + (ok ? "" : " disabled") + " /></td>" +
        "<td>" + (i + 1) + "</td><td><strong>" + esc(r.empCode) + "</strong></td>" +
        '<td class="yk-td-left"><div class="yk-emp-name">' + esc(r.empName) + '</div><div class="yk-emp-desig">' + esc(r.desigName) + "</div></td>" +
        '<td class="yk-td-left">' + esc(r.secName) + "</td><td>" + esc(r.joiningDateDisp || "-") + "</td>" +
        "<td>" + (!locked ? '<input type="date" class="yk-inp-sm yk-sel-lwd" data-emp-id="' + r.empId + '" value="' + esc(r.lwdIso) + '" />' : esc(r.lwdIso || "-")) + "</td>" +
        '<td class="yk-cell-yrs">' + esc(fmtSvc(r.serviceYears, r.serviceMonths)) + '</td>' +
        '<td class="yk-td-right">' + fmt(r.abasic) + '</td>' +
        '<td class="yk-cell-days">' + esc(daysDisp) + "</td>" +
        '<td class="yk-td-right yk-cell-pay"><strong>' + fmt(r.payableAmt) + '</strong></td>' +
        '<td class="yk-td-right yk-cell-pay2"><strong>' + fmt(r.opt2PayableAmt) + '</strong></td>' +
        '<td class="yk-cell-status"><span class="yk-badge ' + bCls + '">' + esc(r.checkReason) + "</span></td>" +
        "<td>" + (!locked ? '<input type="text" class="yk-inp-sm yk-sel-rem" maxlength="400" placeholder="Remarks" value="' + esc(r.remarks) + '" />' : "<small>" + esc(r.remarks) + "</small>") + "</td></tr>";
    });
    tb.innerHTML = h;
    if ($("yk-sel-chk-all")) $("yk-sel-chk-all").checked = false;
    updateSelSum();
  }

  function onActiveLwdChange(inp) {
    var id = Number(inp.dataset.empId), tr = inp.closest("tr");
    var r = S.activeRows.find(function (x) { return x.empId === id; });
    if (!r || !tr) return;
    r.lwdIso = inp.value;
    var c = calcBenefit(r.joiningDateIso, inp.value, r.abasic);
    r.serviceMonths = c.months; r.serviceYears = c.years; r.entitledDays = c.days;
    r.payableAmt = c.opt1Payable; r.opt2PayableAmt = c.opt2Payable;
    tr.querySelector(".yk-cell-yrs").textContent = fmtSvc(c.years, c.months);
    tr.querySelector(".yk-cell-days").textContent = String(c.days);
    tr.querySelector(".yk-cell-pay").innerHTML = "<strong>" + fmt(c.opt1Payable) + "</strong>";
    tr.querySelector(".yk-cell-pay2").innerHTML = "<strong>" + fmt(c.opt2Payable) + "</strong>";
    var chk = tr.querySelector(".yk-sel-chk"), st = tr.querySelector(".yk-cell-status");
    var err = c.dateErr ? "LWD < Joining Date" : c.months < 3 ? "Service < 3 Months" : Number(r.abasic) <= 0 ? "Basic Salary = 0" : "";
    if (err) {
      r.checkState = "INELIGIBLE"; r.checkReason = err;
      chk.checked = false; chk.disabled = true; chk.dataset.payable = "0"; chk.dataset.payableOpt2 = "0";
      st.innerHTML = '<span class="yk-badge yk-b-red">' + esc(err) + "</span>";
      tr.className = "yk-row-inelig";
    } else {
      r.checkState = "ELIGIBLE"; r.checkReason = c.years === 0 ? "Eligible (3-11 Mon)" : "Eligible (Active)";
      chk.disabled = false; chk.dataset.payable = String(c.opt1Payable); chk.dataset.payableOpt2 = String(c.opt2Payable);
      st.innerHTML = '<span class="yk-badge yk-b-green">' + esc(r.checkReason) + "</span>";
      tr.className = "";
    }
    updateSelSum();
  }

  function updateSelSum() {
    var boxes = document.querySelectorAll("#yk-tbody-select .yk-sel-chk:checked"), tot1 = 0, tot2 = 0;
    boxes.forEach(function (b) {
      tot1 += Number(b.dataset.payable || 0);
      tot2 += Number(b.dataset.payableOpt2 || 0);
    });
    txt("yk-sel-count", String(boxes.length));
    txt("yk-sel-payable", fmt(tot1));
    txt("yk-sel-payable-opt2", fmt(tot2));
    if ($("yk-btn-save-queue")) $("yk-btn-save-queue").disabled = !boxes.length;
  }

  function saveSelected() {
    var boxes = document.querySelectorAll("#yk-tbody-select .yk-sel-chk:checked");
    if (!boxes.length) return toast("warn", "Please select at least one eligible active employee.");
    var f01 = [], f02 = [], f03 = [], f04 = [], sep = val("yk-ended-status");
    boxes.forEach(function (b) {
      var tr = b.closest("tr");
      f01.push(b.value);
      f02.push((tr.querySelector(".yk-sel-lwd") && tr.querySelector(".yk-sel-lwd").value) || todayIso());
      f03.push(sep);
      f04.push((tr.querySelector(".yk-sel-rem") && tr.querySelector(".yk-sel-rem").value) || "");
    });
    var btn = $("yk-btn-save-queue");
    btn.disabled = true; btn.textContent = "Checking & Saving...";
    ajax({ x01: "SAVE_QUEUE", f01: f01, f02: f02, f03: f03, f04: f04 }, function (r) {
      var msg = "Auto-Check complete: <strong>" + (r.savedCount || 0) + "</strong> saved" + (r.skippedCount ? ", <strong>" + r.skippedCount + "</strong> skipped" : "");
      if (r.errors && r.errors.length) msg += "<br/><small>" + r.errors.map(esc).join("<br/>") + "</small>";
      toast(r.savedCount > 0 ? "ok" : "warn", msg);
      refreshAll();
    }, function () { btn.textContent = "Auto-Check & Save to Queue"; });
  }

  /* ---- TAB 2: Service Benefit Queue & Apply ---- */
  function loadQueue() {
    var tb = $("yk-tbody-queue");
    if (tb) tb.innerHTML = '<tr><td colspan="15" class="yk-empty">Loading Service Benefit Queue...</td></tr>';
    ajax({ x01: "LOAD_QUEUE", x02: val("yk-dpt-id"), x03: val("yk-emp-id"), x04: val("yk-q-status") || "ACTIVE_QUEUE" }, function (r) {
      S.queueRows = r.rows || [];
      renderQueue();
    });
  }

  function renderQueue() {
    var tb = $("yk-tbody-queue"); if (!tb) return;
    var q = val("yk-q-search").trim().toLowerCase(), pc = 0, list = [];
    S.queueRows.forEach(function (r) {
      if (r.queueStatus === "PENDING" && !r.finalCnt) pc++;
      if (q && (r.empCode + " " + r.empName + " " + (r.desigName || "") + " " + (r.secName || "") + " " + (r.remarks || "")).toLowerCase().indexOf(q) < 0) return;
      list.push(r);
    });
    txt("yk-tab-cnt-queue", String(pc));
    if (!list.length) {
      tb.innerHTML = '<tr><td colspan="15" class="yk-empty">No employees in the Service Benefit Queue for this filter.</td></tr>';
      if ($("yk-q-chk-all")) $("yk-q-chk-all").checked = false;
      return updateQueueSum();
    }
    var h = "";
    list.forEach(function (r, i) {
      var canEdit = r.queueStatus === "PENDING" && !r.finalCnt && r.empStatus === "A";
      var canApply = (r.queueStatus === "PENDING" || r.queueStatus === "CALCULATED") && !r.finalCnt && r.empStatus === "A";
      var st = r.finalCnt > 0 ? '<span class="yk-badge yk-b-indigo">Finalized</span>'
        : '<span class="yk-badge ' + (r.queueStatus === "PENDING" ? "yk-b-amber" : r.queueStatus === "CALCULATED" ? "yk-b-blue" : r.queueStatus === "ENDED" ? "yk-b-green" : "yk-b-slate") + '">' + esc(r.queueStatus) + "</span>";
      var sepOpts = ["", "R", "T", "L", "O"].map(function (v) { return '<option value="' + v + '"' + ((r.endedStatus || "") === v ? " selected" : "") + ">" + (v || "-") + "</option>"; }).join("");
      h += '<tr data-sb-emp-id="' + r.sbEmpId + '" data-emp-id="' + r.empId + '">' +
        '<td><input type="checkbox" class="yk-q-chk" value="' + r.empId + '" data-payable="' + r.payableAmt + '" data-payable-opt2="' + (r.opt2PayableAmt || 0) + '"' + (canApply ? "" : " disabled") + " /></td>" +
        "<td>" + (i + 1) + "</td><td><strong>" + esc(r.empCode) + "</strong></td>" +
        '<td class="yk-td-left"><div class="yk-emp-name">' + esc(r.empName) + '</div><div class="yk-emp-desig">' + esc(r.desigName) + "</div></td>" +
        '<td class="yk-td-left">' + esc(r.secName) + "</td><td>" + esc(r.joiningDateDisp || "-") + "</td>" +
        "<td>" + (canEdit ? '<input type="date" class="yk-inp-sm yk-q-lwd" value="' + esc(r.lwdIso) + '" />' : esc(r.lwdDisp || "-")) + "</td>" +
        '<td class="yk-q-yrs">' + esc(fmtSvc(r.serviceYears, r.serviceMonths)) + '</td><td class="yk-td-right">' + fmt(r.abasic) + '</td>' +
        '<td class="yk-td-right yk-q-pay"><strong>' + fmt(r.payableAmt) + "</strong></td>" +
        '<td class="yk-td-right yk-q-pay2"><strong>' + fmt(r.opt2PayableAmt) + "</strong></td>" +
        "<td>" + (canEdit ? '<select class="yk-inp-sm yk-q-sep">' + sepOpts + "</select>" : esc(r.endedStatus || "-")) + "</td>" +
        "<td>" + st + (r.tempCnt > 0 && !r.finalCnt ? ' <span class="yk-badge yk-b-amber">TEMP</span>' : "") + "</td>" +
        "<td>" + (canEdit ? '<input type="text" class="yk-inp-sm yk-q-rem" maxlength="400" value="' + esc(r.remarks) + '" />' : "<small>" + esc(r.remarks) + "</small>") + "</td>" +
        '<td><div class="yk-row-actions">' +
        (canEdit
          ? '<button type="button" class="yk-btn yk-btn-xs yk-btn-primary yk-act-q-save" data-id="' + r.sbEmpId + '">Save</button>' +
            '<button type="button" class="yk-btn yk-btn-xs yk-btn-danger-outline yk-act-q-cancel" data-id="' + r.sbEmpId + '" data-name="' + esc(r.empCode + " - " + r.empName) + '">Remove</button>'
          : '<span class="yk-badge yk-b-slate">' + (r.finalCnt > 0 ? "Locked" : "Read-only") + "</span>") +
        "</div></td></tr>";
    });
    tb.innerHTML = h;
    if ($("yk-q-chk-all")) $("yk-q-chk-all").checked = false;
    updateQueueSum();
  }

  function updateQueueSum() {
    var boxes = document.querySelectorAll("#yk-tbody-queue .yk-q-chk:checked"), tot1 = 0, tot2 = 0;
    boxes.forEach(function (b) {
      tot1 += Number(b.dataset.payable || 0);
      tot2 += Number(b.dataset.payableOpt2 || 0);
    });
    txt("yk-q-count", String(boxes.length));
    txt("yk-q-payable", fmt(tot1));
    txt("yk-q-payable-opt2", fmt(tot2));
    if ($("yk-btn-apply-temp")) $("yk-btn-apply-temp").disabled = !boxes.length;
    if ($("yk-btn-apply-final")) $("yk-btn-apply-final").disabled = !boxes.length;
  }

  function applyBenefit(mode) {
    var boxes = document.querySelectorAll("#yk-tbody-queue .yk-q-chk:checked");
    if (!boxes.length) return toast("warn", "Select at least one employee from the Queue.");
    var ids = Array.from(boxes).map(function (b) { return b.value; });
    var run = function () {
      var btn = $(mode === "FINAL" ? "yk-btn-apply-final" : "yk-btn-apply-temp"), lbl = btn.textContent;
      btn.disabled = true; btn.textContent = "Processing...";
      ajax({ x01: mode === "FINAL" ? "APPLY_FINAL" : "APPLY_TEMP", f01: ids }, function (r) {
        toast("ok", esc(r.message || "Processed."));
        refreshAll();
        switchTab("benefits");
      }, function () { btn.textContent = lbl; });
    };
    if (mode !== "FINAL") return run();
    openModal({
      title: "Confirm Final Submit (Both Options)",
      body: "<p>Final Submit Service Benefit (<strong>Option 1 + Option 2</strong>) for <strong>" + ids.length + '</strong> active employee(s)?</p><p style="color:#b91c1c;margin-top:8px;"><strong>Warning:</strong> Final submitted records are permanently locked and cannot be deleted or edited.</p>',
      okText: "Final Submit & Lock", okCls: "yk-btn-primary",
      onOk: function () { closeModal(); run(); }
    });
  }

  /* ---- TAB 3: Processed Benefits ---- */
  function loadBenefits() {
    var tb = $("yk-tbody-benefits");
    if (tb) tb.innerHTML = '<tr><td colspan="17" class="yk-empty">Loading processed benefits...</td></tr>';
    ajax({ x01: "LOAD_BENEFITS", x02: val("yk-dpt-id"), x03: val("yk-emp-id") }, function (r) {
      S.benefitRows = r.rows || [];
      renderBenefits();
    });
  }

  function renderBenefits() {
    var tb = $("yk-tbody-benefits"); if (!tb) return;
    var q = val("yk-b-search").trim().toLowerCase(), f = S.bFilter, list = [];
    S.benefitRows.forEach(function (r) {
      if (f === "TEMP" && r.recordType !== "TEMP") return;
      if (f === "FINAL" && !(r.recordType === "FINAL" && r.benefitStatus === "FINAL")) return;
      if (f === "PAID" && r.benefitStatus !== "PAID") return;
      if (q && (r.empCode + " " + r.empName + " " + (r.desigName || "") + " " + (r.secName || "") + " " + (r.remarks || "")).toLowerCase().indexOf(q) < 0) return;
      list.push(r);
    });
    txt("yk-tab-cnt-benefits", String(S.benefitRows.length));
    if (!list.length) {
      tb.innerHTML = '<tr><td colspan="17" class="yk-empty">No processed Service Benefit records found.</td></tr>';
      return;
    }
    var h = "";
    list.forEach(function (r, i) {
      var nm = esc(r.empCode + " - " + r.empName);
      var paySummary = "Opt 1: " + fmt(r.payableAmt) + " / Opt 2: " + fmt(r.opt2PayableAmt);
      var daysDisp = String(r.entitledDays);
      var act = r.recordType === "TEMP"
        ? (r.isEligibleFinal === "Y" ? '<button type="button" class="yk-btn yk-btn-xs yk-btn-success yk-act-b-final" data-id="' + r.sbId + '" data-name="' + nm + '">Final Submit</button>' : "") +
          '<button type="button" class="yk-btn yk-btn-xs yk-btn-danger-outline yk-act-b-del" data-id="' + r.sbId + '" data-name="' + nm + '">Delete</button>'
        : r.benefitStatus === "FINAL"
        ? '<button type="button" class="yk-btn yk-btn-xs yk-btn-primary yk-act-b-paid" data-id="' + r.sbId + '" data-name="' + nm + '" data-payable="' + esc(paySummary) + '">Mark Paid</button>'
        : '<span class="yk-badge yk-b-green">&#10003; Paid</span>';
      h += "<tr><td>" + (i + 1) + "</td>" +
        '<td><span class="yk-badge ' + (r.recordType === "FINAL" ? "yk-b-indigo" : "yk-b-amber") + '">' + esc(r.recordType) + "</span></td>" +
        '<td><span class="yk-badge ' + (r.benefitStatus === "PAID" ? "yk-b-green" : r.benefitStatus === "FINAL" ? "yk-b-blue" : "yk-b-amber") + '">' + esc(r.benefitStatus) + "</span></td>" +
        "<td><strong>" + esc(r.empCode) + "</strong></td>" +
        '<td class="yk-td-left"><div class="yk-emp-name">' + esc(r.empName) + '</div><div class="yk-emp-desig">' + esc(r.desigName) + "</div></td>" +
        '<td class="yk-td-left">' + esc(r.secName) + "</td><td>" + esc(r.joiningDateDisp) + "</td><td>" + esc(r.lwdDisp) + "</td>" +
        "<td>" + esc(fmtSvc(r.serviceYears, r.serviceMonths)) + "</td>" +
        '<td class="yk-td-right">' + fmt(r.abasic) + "</td><td>" + esc(daysDisp) + "</td>" +
        '<td class="yk-td-right">' + fmt(r.totalBenefit) + '</td><td class="yk-td-right"><strong>' + fmt(r.payableAmt) + "</strong></td>" +
        '<td class="yk-td-right">' + fmt(r.opt2TotalBenefit) + '</td><td class="yk-td-right"><strong>' + fmt(r.opt2PayableAmt) + "</strong></td>" +
        "<td>" + esc(r.paidDateDisp || "-") + '</td><td><div class="yk-row-actions">' + act + "</div></td></tr>";
    });
    tb.innerHTML = h;
  }

  function refreshAll() {
    loadDashboard();
    loadQueue();
    loadBenefits();
    if (val("yk-dpt-id") || val("yk-emp-id")) loadActive();
  }

  function bindEvents() {
    var root = $("yk-sb-app");
    if (!root || root.dataset.bound === "1") return;
    root.dataset.bound = "1";

    root.querySelectorAll(".yk-tab").forEach(function (t) {
      t.addEventListener("click", function () { switchTab(t.dataset.tab); });
    });
    $("yk-btn-refresh-all").addEventListener("click", refreshAll);
    $("yk-dpt-id").addEventListener("change", function () {
      loadEmpLov(this.value);
      loadDashboard(); loadQueue(); loadBenefits();
      if (this.value) loadActive(); else { S.activeRows = []; renderActive(); }
    });
    $("yk-emp-id").addEventListener("change", function () {
      loadDashboard(); loadQueue(); loadBenefits();
      if (this.value || val("yk-dpt-id")) loadActive();
    });
    $("yk-default-lwd").addEventListener("change", function () { if (val("yk-dpt-id") || val("yk-emp-id")) loadActive(); });
    $("yk-btn-load-active").addEventListener("click", function () { switchTab("select"); loadActive(); });

    /* Tab 1 */
    $("yk-sel-search").addEventListener("input", renderActive);
    $("yk-sel-filter").addEventListener("change", renderActive);
    $("yk-sel-chk-all").addEventListener("change", function () {
      var c = this.checked;
      document.querySelectorAll("#yk-tbody-select .yk-sel-chk:not(:disabled)").forEach(function (b) { b.checked = c; });
      updateSelSum();
    });
    $("yk-tbody-select").addEventListener("change", function (e) {
      if (e.target.classList.contains("yk-sel-chk")) updateSelSum();
      else if (e.target.classList.contains("yk-sel-lwd")) onActiveLwdChange(e.target);
    });
    $("yk-btn-save-queue").addEventListener("click", saveSelected);

    /* Tab 2 */
    $("yk-q-search").addEventListener("input", renderQueue);
    $("yk-q-status").addEventListener("change", loadQueue);
    $("yk-q-chk-all").addEventListener("change", function () {
      var c = this.checked;
      document.querySelectorAll("#yk-tbody-queue .yk-q-chk:not(:disabled)").forEach(function (b) { b.checked = c; });
      updateQueueSum();
    });
    $("yk-tbody-queue").addEventListener("change", function (e) {
      if (e.target.classList.contains("yk-q-chk")) return updateQueueSum();
      var tr = e.target.closest("tr"); if (!tr) return;
      tr.classList.add("yk-row-dirty");
      if (e.target.classList.contains("yk-q-lwd")) {
        var r = S.queueRows.find(function (x) { return x.sbEmpId === Number(tr.dataset.sbEmpId); });
        if (r) {
          var c = calcBenefit(r.joiningDateIso, e.target.value, r.abasic);
          tr.querySelector(".yk-q-yrs").textContent = fmtSvc(c.years, c.months);
          tr.querySelector(".yk-q-pay").innerHTML = "<strong>" + fmt(c.opt1Payable) + "</strong>";
          tr.querySelector(".yk-q-pay2").innerHTML = "<strong>" + fmt(c.opt2Payable) + "</strong>";
          var chk = tr.querySelector(".yk-q-chk");
          if (chk) { chk.dataset.payable = String(c.opt1Payable); chk.dataset.payableOpt2 = String(c.opt2Payable); }
          updateQueueSum();
        }
      }
    });
    $("yk-tbody-queue").addEventListener("click", function (e) {
      var bs = e.target.closest(".yk-act-q-save"), bc = e.target.closest(".yk-act-q-cancel");
      if (bs) {
        var tr = bs.closest("tr");
        ajax({
          x01: "UPDATE_QUEUE_ROW", x02: bs.dataset.id,
          x03: tr.querySelector(".yk-q-lwd").value,
          x04: tr.querySelector(".yk-q-sep").value,
          x05: tr.querySelector(".yk-q-rem").value
        }, function (r) { toast("ok", esc(r.message || "Updated.")); loadQueue(); loadBenefits(); });
      } else if (bc) {
        openModal({
          title: "Remove from Queue",
          body: "<p>Remove <strong>" + esc(bc.dataset.name) + "</strong> from the pending Service Benefit queue?</p>",
          okText: "Yes, Remove", okCls: "yk-btn-danger",
          onOk: function () {
            closeModal();
            ajax({ x01: "CANCEL_QUEUE_ROW", x02: bc.dataset.id }, function (r) { toast("ok", esc(r.message)); refreshAll(); });
          }
        });
      }
    });
    $("yk-btn-apply-temp").addEventListener("click", function () { applyBenefit("TEMP"); });
    $("yk-btn-apply-final").addEventListener("click", function () { applyBenefit("FINAL"); });

    /* Tab 3 */
    $("yk-b-search").addEventListener("input", renderBenefits);
    $("yk-b-chips").addEventListener("click", function (e) {
      var ch = e.target.closest(".yk-chip"); if (!ch) return;
      S.bFilter = ch.dataset.bfilter || "ALL";
      $("yk-b-chips").querySelectorAll(".yk-chip").forEach(function (x) { x.classList.toggle("active", x === ch); });
      renderBenefits();
    });
    $("yk-btn-clear-temp").addEventListener("click", function () {
      var dpt = val("yk-dpt-id");
      openModal({
        title: "Clear All TEMP Calculations",
        body: "<p>Delete all <strong>TEMP</strong> rows" + (dpt ? " for the selected section" : "") + "? (FINAL/PAID rows are untouched.)</p>",
        okText: "Clear TEMP", okCls: "yk-btn-danger",
        onOk: function () {
          closeModal();
          ajax({ x01: "CLEAR_ALL_TEMP", x02: dpt }, function (r) { toast("ok", esc(r.message)); refreshAll(); });
        }
      });
    });
    $("yk-tbody-benefits").addEventListener("click", function (e) {
      var bf = e.target.closest(".yk-act-b-final"), bd = e.target.closest(".yk-act-b-del"), bp = e.target.closest(".yk-act-b-paid");
      if (bf) {
        openModal({
          title: "Final Submit (Both Options)", okText: "Final Submit", okCls: "yk-btn-success",
          body: "<p>Promote <strong>" + esc(bf.dataset.name) + '</strong> to <strong>FINAL</strong> (locks both Option 1 &amp; Option 2)?</p><p style="color:#b91c1c;margin-top:8px;">Once finalized, it is locked permanently.</p>',
          onOk: function () { closeModal(); ajax({ x01: "FINALIZE_TEMP_ROW", x02: bf.dataset.id }, function (r) { toast("ok", esc(r.message)); refreshAll(); }); }
        });
      } else if (bd) {
        openModal({
          title: "Delete TEMP Row", okText: "Delete", okCls: "yk-btn-danger",
          body: "<p>Delete temporary record for <strong>" + esc(bd.dataset.name) + "</strong>?</p>",
          onOk: function () { closeModal(); ajax({ x01: "DELETE_TEMP_ROW", x02: bd.dataset.id }, function (r) { toast("ok", esc(r.message)); refreshAll(); }); }
        });
      } else if (bp) {
        openModal({
          title: "Mark Service Benefit as PAID", okText: "Confirm Paid", okCls: "yk-btn-success",
          body: "<p>Mark <strong>" + esc(bp.dataset.name) + "</strong> (Payable: <strong>" + esc(bp.dataset.payable) + "</strong>) as PAID?</p>" +
            '<div class="yk-field"><label for="yk-m-pdate">Payment Date</label><input type="date" id="yk-m-pdate" class="yk-control" value="' + todayIso() + '" /></div>' +
            '<div class="yk-field"><label for="yk-m-prem">Payment Remarks</label><input type="text" id="yk-m-prem" class="yk-control" maxlength="400" placeholder="Optional note" /></div>',
          onOk: function () {
            var pd = val("yk-m-pdate") || todayIso(), pr = val("yk-m-prem");
            closeModal();
            ajax({ x01: "MARK_PAID_ROW", x02: bp.dataset.id, x03: pd, x04: pr }, function (r) { toast("ok", esc(r.message)); refreshAll(); });
          }
        });
      }
    });

    /* Modal */
    $("yk-modal-close").onclick = closeModal;
    $("yk-modal-cancel").onclick = closeModal;
    $("yk-modal-confirm").onclick = function () { if (S.onConfirm) S.onConfirm(); };
    $("yk-modal-backdrop").addEventListener("click", function (e) { if (e.target === this) closeModal(); });
    document.addEventListener("keydown", function (e) { if (e.key === "Escape") closeModal(); });
  }

  return {
    init: function () { bindEvents(); loadEmpLov(""); loadDashboard(); loadQueue(); loadBenefits(); },
    refreshAll: refreshAll,
    switchTab: switchTab
  };
})();
