/* ============================================================================
   apex/page_100/03_page_js_functions.js
   Upload to: Shared Components -> Static Application Files
   Reference in Page 100 -> JavaScript -> File URLs:
     APEX 21.2+ : #APP_FILES#03_page_js_functions.js
     APEX <=21.1: #APP_IMAGES#03_page_js_functions.js
   (Leave "Function and Global Variable Declaration" empty.)
   ============================================================================ */
window.YKSB = (function () {
  "use strict";
  var AJAX = "SB_PAGE100_AJAX";
  var S = { activeTab: "select", activeRows: [], queueRows: [], benefitRows: [], bFilter: "ALL", onConfirm: null, lovs: {} };
  var openLov = null;

  function $(id) { return document.getElementById(id); }
  function val(id) { var el = $(id); return el ? el.value : ""; }
  function txt(id, v) { var el = $(id); if (el) el.textContent = v; }
  function esc(v) {
    return v == null ? "" : String(v).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/'/g, "&#39;");
  }
  function escRe(s) { return s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"); }
  function highlight(text, tokens) {
    var safe = esc(text || "");
    if (!tokens || !tokens.length || !safe) return safe;
    var pat = tokens.map(escRe).filter(Boolean).join("|");
    if (!pat) return safe;
    return safe.replace(new RegExp("(" + pat + ")", "gi"), "<mark>$1</mark>");
  }
  function fmt(n) { var x = Number(n || 0); return isNaN(x) ? "0" : Math.round(x).toLocaleString(); }
  function fmtBasic(abasic, deptType) {
    return fmt(abasic) + (deptType === "P" ? ' <span class="yk-badge yk-b-amber" title="Production-based (TYPE=P): Gross &amp; Basic fixed at 9,000">P</span>' : "");
  }
  function fmtSvc(years, months) {
    var y = Number(years || 0), m = Number(months || 0);
    return y >= 1 ? (y + " Yr") : (m + " Mon");
  }
  var MONTHS = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"];
  function pad2(n) { return String(n).padStart(2, "0"); }
  function parseDateStr(str) {
    if (!str) return null;
    var s = String(str).trim().toUpperCase();
    var m1 = s.match(/^(\d{1,2})-([A-Z]{3})-(\d{4})$/);
    if (m1) {
      var d = Number(m1[1]), mi = MONTHS.indexOf(m1[2]), y = Number(m1[3]);
      if (mi < 0 || d < 1 || d > 31) return null;
      var maxD = new Date(y, mi + 1, 0).getDate();
      if (d > maxD) return null;
      return { y: y, m: mi + 1, d: d, iso: y + "-" + pad2(mi + 1) + "-" + pad2(d), dmy: pad2(d) + "-" + MONTHS[mi] + "-" + y };
    }
    var m2 = s.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/);
    if (m2) {
      var y2 = Number(m2[1]), mo2 = Number(m2[2]), d2 = Number(m2[3]);
      if (mo2 < 1 || mo2 > 12 || d2 < 1 || d2 > new Date(y2, mo2, 0).getDate()) return null;
      return { y: y2, m: mo2, d: d2, iso: y2 + "-" + pad2(mo2) + "-" + pad2(d2), dmy: pad2(d2) + "-" + MONTHS[mo2 - 1] + "-" + y2 };
    }
    return null;
  }
  function isoToDmy(iso) { var p = parseDateStr(iso); return p ? p.dmy : (iso || ""); }
  function todayIso() {
    var d = new Date();
    return d.getFullYear() + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate());
  }
  function todayDmy() {
    var d = new Date();
    return pad2(d.getDate()) + "-" + MONTHS[d.getMonth()] + "-" + d.getFullYear();
  }
  function dateInputHtml(opts) {
    var p = parseDateStr(opts.value);
    var dmy = p ? p.dmy : esc(opts.value || "");
    var iso = p ? p.iso : "";
    var wrapCls = "yk-date-wrap" + (opts.small ? " yk-date-wrap-sm" : "");
    var inpCls = (opts.small ? "yk-inp-sm " : "yk-control ") + "yk-date-inp" + (opts.cls ? " " + opts.cls : "");
    var idAttr = opts.id ? ' id="' + esc(opts.id) + '"' : "";
    var dataAttr = opts.dataAttr || "";
    return '<div class="' + wrapCls + '">' +
      '<input type="text"' + idAttr + ' class="' + inpCls + '"' + dataAttr + ' value="' + esc(dmy) + '" placeholder="DD-MON-YYYY" maxlength="11" autocomplete="off" />' +
      '<button type="button" class="yk-date-btn" tabindex="-1" title="Pick date">&#128197;</button>' +
      '<input type="date" class="yk-date-native" tabindex="-1" aria-hidden="true" value="' + esc(iso) + '" />' +
    "</div>";
  }
  function calcBenefit(joinStr, lwdStr, basic) {
    var b = Number(basic || 0);
    var jp = parseDateStr(joinStr), lp = parseDateStr(lwdStr);
    if (!jp || !lp) {
      return { months: 0, years: 0, days: 0, opt1Total: 0, opt1Payable: 0, opt2Total: 0, opt2Payable: 0, noticeMonths: 2, noticeTotal: 0, noticeNetPay: 0, dateErr: false };
    }
    if (lp.y < jp.y || (lp.y === jp.y && (lp.m < jp.m || (lp.m === jp.m && lp.d < jp.d)))) {
      return { months: 0, years: 0, days: 0, opt1Total: 0, opt1Payable: 0, opt2Total: 0, opt2Payable: 0, noticeMonths: 2, noticeTotal: 0, noticeNetPay: 0, dateErr: true };
    }
    var totalMonths = (lp.y - jp.y) * 12 + (lp.m - jp.m) - (lp.d < jp.d ? 1 : 0);
    var lastDayJ = new Date(jp.y, jp.m, 0).getDate();
    var lastDayL = new Date(lp.y, lp.m, 0).getDate();
    if (jp.d === lastDayJ && lp.d === lastDayL) {
      totalMonths = (lp.y - jp.y) * 12 + (lp.m - jp.m);
    }
    if (totalMonths < 0) totalMonths = 0;
    var y = Math.floor(totalMonths / 12);
    var days = y >= 10 ? 30 : y >= 4 ? 15 : (y >= 1 || totalMonths >= 3) ? 7 : 0;
    var noticeTot = b > 0 ? Math.round(b * 2) : 0;
    var noticeNet = noticeTot - (noticeTot > 10 ? 10 : 0);
    if (totalMonths < 3 || !days || b <= 0) {
      return { months: totalMonths, years: y, days: days, opt1Total: 0, opt1Payable: 0, opt2Total: 0, opt2Payable: 0, noticeMonths: 2, noticeTotal: noticeTot, noticeNetPay: noticeNet, dateErr: false };
    }
    // 3 to 11 months: Option 1 treated as 1 year (7 days), Option 2 gets 1 month Basic Salary
    var opt1Tot = y === 0 ? Math.round(1 * (b / 30) * 7) : Math.round(y * (b / 30) * days);
    var opt2Tot = y === 0 ? Math.round(b) : Math.round(y * b);
    var opt1Pay = opt1Tot - (opt1Tot > 10 ? 10 : 0);
    var opt2Pay = opt2Tot - (opt2Tot > 10 ? 10 : 0);
    return { months: totalMonths, years: y, days: days, opt1Total: opt1Tot, opt1Payable: opt1Pay, opt2Total: opt2Tot, opt2Payable: opt2Pay, noticeMonths: 2, noticeTotal: noticeTot, noticeNetPay: noticeNet, dateErr: false };
  }

  /* ---- Reusable Inline-Search Popup LOV Widget ---- */
  function createSearchLov(selectId, cfg) {
    var sel = $(selectId);
    if (!sel) return null;
    cfg = cfg || {};
    var placeholder = cfg.placeholder || "-- All --";
    var searchPlaceholder = cfg.searchPlaceholder || "Type to search...";
    var maxRender = cfg.maxRender || 150;
    var items = [];
    var filtered = [];
    var activeIdx = -1;
    var curVal = sel.value || "";

    var wrap = document.createElement("div");
    wrap.className = "yk-lov";
    wrap.innerHTML =
      '<button type="button" class="yk-lov-trigger" aria-haspopup="listbox" aria-expanded="false">' +
        '<span class="yk-lov-text is-placeholder">' + esc(placeholder) + "</span>" +
        '<span class="yk-lov-icons">' +
          '<span class="yk-lov-clear" title="Clear selection" hidden>&times;</span>' +
          '<span class="yk-lov-caret">&#9662;</span>' +
        "</span>" +
      "</button>" +
      '<div class="yk-lov-panel" hidden>' +
        '<div class="yk-lov-search-wrap">' +
          '<span class="yk-lov-search-ico">&#128269;</span>' +
          '<input type="text" class="yk-lov-search" placeholder="' + esc(searchPlaceholder) + '" autocomplete="off" />' +
          '<span class="yk-lov-meta"></span>' +
        "</div>" +
        '<div class="yk-lov-list" role="listbox"></div>' +
      "</div>";

    sel.classList.add("yk-lov-native");
    sel.tabIndex = -1;
    sel.parentNode.insertBefore(wrap, sel.nextSibling);

    var trigger = wrap.querySelector(".yk-lov-trigger");
    var textEl  = wrap.querySelector(".yk-lov-text");
    var clearEl = wrap.querySelector(".yk-lov-clear");
    var panel   = wrap.querySelector(".yk-lov-panel");
    var search  = wrap.querySelector(".yk-lov-search");
    var metaEl  = wrap.querySelector(".yk-lov-meta");
    var listEl  = wrap.querySelector(".yk-lov-list");

    function syncNativeOptions() {
      var h = '<option value="">' + esc(placeholder) + "</option>";
      items.forEach(function (it) {
        h += '<option value="' + esc(it.value) + '">' + esc(it.display || it.label) + "</option>";
      });
      sel.innerHTML = h;
      sel.value = curVal;
    }

    function updateTrigger() {
      var found = items.find(function (it) { return String(it.value) === String(curVal); });
      if (found) {
        textEl.textContent = found.display || (found.code ? found.code + " - " + found.label : found.label);
        textEl.classList.remove("is-placeholder");
        clearEl.hidden = false;
      } else {
        textEl.textContent = items.length && cfg.countInPlaceholder ? placeholder.replace(/--$/, "(" + items.length + ") --") : placeholder;
        textEl.classList.add("is-placeholder");
        clearEl.hidden = true;
      }
    }

    function renderList() {
      var q = search.value.trim().toLowerCase();
      var tokens = q ? q.split(/\s+/).filter(Boolean) : [];
      filtered = [];
      for (var i = 0; i < items.length; i++) {
        var it = items[i];
        if (tokens.length) {
          var hay = it._search;
          var ok = true;
          for (var t = 0; t < tokens.length; t++) {
            if (hay.indexOf(tokens[t]) < 0) { ok = false; break; }
          }
          if (!ok) continue;
        }
        filtered.push(it);
      }

      metaEl.textContent = tokens.length ? (filtered.length + " / " + items.length) : String(items.length);

      var h = "";
      if (!tokens.length) {
        h += '<div class="yk-lov-opt' + (!curVal ? " is-selected" : "") + '" data-val="" data-idx="-1" role="option">' +
             '<div class="yk-lov-opt-main"><div class="yk-lov-opt-title" style="font-weight:500;color:#64748b;">' + esc(placeholder) + "</div></div></div>";
      }

      if (!filtered.length) {
        h += '<div class="yk-lov-empty">No matching records for "' + esc(search.value.trim()) + '".</div>';
        listEl.innerHTML = h;
        activeIdx = -1;
        return;
      }

      var lim = Math.min(filtered.length, maxRender);
      for (var k = 0; k < lim; k++) {
        var r = filtered[k];
        var isSel = String(r.value) === String(curVal);
        var cls = "yk-lov-opt" + (isSel ? " is-selected" : "") + (k === activeIdx ? " is-active" : "");
        h += '<div class="' + cls + '" data-val="' + esc(r.value) + '" data-idx="' + k + '" role="option">' +
             '<div class="yk-lov-opt-main">' +
               '<div class="yk-lov-opt-title">' +
                 (r.code ? '<span class="yk-lov-opt-code">' + highlight(r.code, tokens) + "</span>" : "") +
                 "<span>" + highlight(r.label, tokens) + "</span>" +
               "</div>" +
               (r.sub ? '<div class="yk-lov-opt-sub">' + highlight(r.sub, tokens) + "</div>" : "") +
             "</div>" +
             (r.badge != null && r.badge !== "" ? '<span class="yk-lov-opt-badge">' + esc(r.badge) + "</span>" : "") +
             "</div>";
      }
      if (filtered.length > lim) {
        h += '<div class="yk-lov-more">Showing top ' + lim + " of " + filtered.length + " matches — type more to narrow results.</div>";
      }
      listEl.innerHTML = h;
    }

    function open() {
      if (trigger.disabled) return;
      if (openLov && openLov !== api) openLov.close();
      openLov = api;
      wrap.classList.add("is-open");
      panel.hidden = false;
      trigger.setAttribute("aria-expanded", "true");
      search.value = "";
      activeIdx = -1;
      renderList();
      setTimeout(function () { search.focus(); }, 0);
    }

    function close(refocus) {
      if (panel.hidden) return;
      wrap.classList.remove("is-open");
      panel.hidden = true;
      trigger.setAttribute("aria-expanded", "false");
      if (openLov === api) openLov = null;
      if (refocus) trigger.focus();
    }

    function setValue(newVal, fireChange) {
      var v = newVal == null ? "" : String(newVal);
      var changed = v !== String(curVal);
      curVal = v;
      sel.value = v;
      updateTrigger();
      if (fireChange && changed) {
        sel.dispatchEvent(new Event("change", { bubbles: true }));
      }
    }

    function setItems(newItems, keepValue) {
      items = (newItems || []).map(function (it) {
        var s = [it.code || "", it.label || "", it.sub || "", it.value || ""].join(" ").toLowerCase();
        return { value: String(it.value), code: it.code || "", label: it.label || "", sub: it.sub || "", badge: it.badge, display: it.display || "", _search: s };
      });
      if (!keepValue || !items.some(function (it) { return it.value === String(curVal); })) {
        curVal = "";
      }
      syncNativeOptions();
      updateTrigger();
      if (!panel.hidden) renderList();
    }

    function setLoading(isLoading, msg) {
      trigger.disabled = !!isLoading;
      if (isLoading) {
        close(false);
        textEl.textContent = msg || "Loading...";
        textEl.classList.add("is-placeholder");
        clearEl.hidden = true;
      } else {
        updateTrigger();
      }
    }

    function moveActive(delta) {
      var lim = Math.min(filtered.length, maxRender);
      if (!lim) return;
      activeIdx = activeIdx + delta;
      if (activeIdx < 0) activeIdx = lim - 1;
      if (activeIdx >= lim) activeIdx = 0;
      var opts = listEl.querySelectorAll(".yk-lov-opt[data-idx]");
      opts.forEach(function (el) {
        var idx = Number(el.dataset.idx);
        var act = idx === activeIdx;
        el.classList.toggle("is-active", act);
        if (act && el.scrollIntoView) el.scrollIntoView({ block: "nearest" });
      });
    }

    trigger.addEventListener("click", function (e) {
      if (e.target.closest(".yk-lov-clear")) return;
      if (panel.hidden) open(); else close(false);
    });
    clearEl.addEventListener("click", function (e) {
      e.stopPropagation();
      close(false);
      setValue("", true);
    });
    search.addEventListener("input", function () {
      activeIdx = 0;
      renderList();
    });
    search.addEventListener("keydown", function (e) {
      if (e.key === "ArrowDown") { e.preventDefault(); moveActive(1); }
      else if (e.key === "ArrowUp") { e.preventDefault(); moveActive(-1); }
      else if (e.key === "Enter") {
        e.preventDefault();
        var lim = Math.min(filtered.length, maxRender);
        if (lim > 0) {
          var pick = filtered[activeIdx >= 0 && activeIdx < lim ? activeIdx : 0];
          close(true);
          setValue(pick.value, true);
        }
      } else if (e.key === "Escape") { e.preventDefault(); close(true); }
      else if (e.key === "Tab") { close(false); }
    });
    listEl.addEventListener("click", function (e) {
      var opt = e.target.closest(".yk-lov-opt");
      if (!opt) return;
      close(true);
      setValue(opt.dataset.val || "", true);
    });

    // Hydrate initial items from server-rendered <option>s
    var initItems = [];
    Array.from(sel.options).forEach(function (o) {
      if (!o.value) return;
      initItems.push({ value: o.value, label: o.textContent.trim(), badge: o.dataset.badge || "" });
    });
    var api = { open: open, close: close, setValue: setValue, setItems: setItems, setLoading: setLoading, getValue: function () { return curVal; } };
    setItems(initItems, true);
    S.lovs[selectId] = api;
    return api;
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
    ajax({ x01: "LOAD_DASHBOARD", x02: val("yk-dpt-id"), x03: val("yk-emp-id"), x04: val("yk-dsg-id") }, function (r) {
      var k = r.kpi || {};
      txt("yk-kpi-pending", fmt(k.pendingQueue));
      txt("yk-kpi-temp", fmt(k.tempCount));
      txt("yk-kpi-final", fmt(k.finalCount));
      txt("yk-kpi-paid", fmt(k.paidCount));
      txt("yk-kpi-payable", fmt(k.totalPayableFinal));
      txt("yk-kpi-payable-opt2", fmt(k.totalPayableFinalOpt2));
      txt("yk-kpi-payable-notice", fmt(k.totalPayableFinalNotice));
    });
  }

  function loadEmpLov(dptId, dsgId, reloadDesignations) {
    var empLov = S.lovs["yk-emp-id"], dsgLov = S.lovs["yk-dsg-id"];
    if (empLov) empLov.setLoading(true, "Loading active employees...");
    if (reloadDesignations && dsgLov) dsgLov.setLoading(true, "Loading designations...");
    ajax({ x01: "LOAD_EMP_LOV", x02: dptId || "", x03: dsgId || "" }, function (r) {
      if (reloadDesignations && dsgLov) {
        var dList = (r.designations || []).map(function (d) {
          return { value: d.dsgId, label: d.desigName, badge: d.activeCnt };
        });
        dsgLov.setItems(dList, true);
      }
      if (empLov) {
        var eList = (r.employees || []).map(function (e) {
          var subParts = [];
          if (e.desigName) subParts.push(e.desigName);
          if (e.secName) subParts.push(e.secName);
          return {
            value: e.empId,
            code: e.empCode,
            label: e.empName,
            sub: subParts.join(" • "),
            display: e.empCode + " - " + e.empName + (e.secName ? " [" + e.secName + "]" : "")
          };
        });
        empLov.setItems(eList, true);
      }
    }, function () {
      if (empLov) empLov.setLoading(false);
      if (reloadDesignations && dsgLov) dsgLov.setLoading(false);
    });
  }

  /* ---- TAB 1: Active Employee Selector ---- */
  function loadActive() {
    var dpt = val("yk-dpt-id"), dsg = val("yk-dsg-id"), emp = val("yk-emp-id"), tb = $("yk-tbody-select");
    if (!dpt && !dsg && !emp) {
      S.activeRows = [];
      if (tb) tb.innerHTML = '<tr><td colspan="15" class="yk-empty">Select a <strong>Department / Section</strong>, <strong>Designation</strong>, or <strong>Active Employee</strong> above.</td></tr>';
      txt("yk-tab-cnt-select", "0");
      return updateSelSum();
    }
    if (tb) tb.innerHTML = '<tr><td colspan="15" class="yk-empty">Loading active employees &amp; running auto-check...</td></tr>';
    ajax({ x01: "LOAD_ACTIVE_EMPLOYEES", x02: dpt, x03: emp, x04: val("yk-default-lwd") || todayDmy(), x05: dsg }, function (r) {
      S.activeRows = r.rows || [];
      renderActive();
    });
  }

  function renderActive() {
    var tb = $("yk-tbody-select"); if (!tb) return;
    var q = val("yk-sel-search").trim().toLowerCase(), flt = val("yk-sel-filter") || "ALL";
    var ec = 0, nc = 0, qc = 0, ic = 0, list = [];
    S.activeRows.forEach(function (r) {
      if (r.checkState === "ELIGIBLE") ec++;
      else if (r.checkState === "NOTICE_ONLY") nc++;
      else if (r.checkState === "IN_QUEUE" || r.checkState === "FINALIZED") qc++;
      else ic++;
      if (flt === "SELECTABLE" && r.checkState !== "ELIGIBLE" && r.checkState !== "NOTICE_ONLY") return;
      if (flt === "ELIGIBLE" && r.checkState !== "ELIGIBLE") return;
      if (flt === "NOTICE_ONLY" && r.checkState !== "NOTICE_ONLY") return;
      if (flt === "IN_QUEUE" && r.checkState !== "IN_QUEUE" && r.checkState !== "FINALIZED") return;
      if (flt === "INELIGIBLE" && r.checkState !== "INELIGIBLE") return;
      if (q && (r.empCode + " " + r.empName + " " + (r.desigName || "") + " " + (r.secName || "")).toLowerCase().indexOf(q) < 0) return;
      list.push(r);
    });
    txt("yk-tab-cnt-select", String(ec + nc));
    if ($("yk-sel-pills"))
      $("yk-sel-pills").innerHTML = '<span class="yk-badge yk-b-green">SB + Notice: ' + ec + '</span><span class="yk-badge yk-b-purple">Notice Only: ' + nc + '</span><span class="yk-badge yk-b-blue">In Queue/Final: ' + qc + '</span><span class="yk-badge yk-b-red">Not Eligible: ' + ic + "</span>";
    if (!list.length) {
      tb.innerHTML = '<tr><td colspan="15" class="yk-empty">No matching active employees found.</td></tr>';
      if ($("yk-sel-chk-all")) $("yk-sel-chk-all").checked = false;
      return updateSelSum();
    }
    var h = "";
    list.forEach(function (r, i) {
      var ok = r.checkState === "ELIGIBLE" || r.checkState === "NOTICE_ONLY";
      var locked = r.checkState === "IN_QUEUE" || r.checkState === "FINALIZED";
      var trCls = r.checkState === "INELIGIBLE" ? "yk-row-inelig" : locked ? "yk-row-queued" : "";
      var bCls = r.checkState === "ELIGIBLE" ? "yk-b-green" : r.checkState === "NOTICE_ONLY" ? "yk-b-purple" : r.checkState === "FINALIZED" ? "yk-b-indigo" : r.checkState === "IN_QUEUE" ? "yk-b-blue" : "yk-b-red";
      var daysDisp = String(r.entitledDays);
      h += '<tr class="' + trCls + '" data-emp-id="' + r.empId + '">' +
        '<td><input type="checkbox" class="yk-sel-chk" value="' + r.empId + '" data-payable="' + r.payableAmt + '" data-payable-opt2="' + (r.opt2PayableAmt || 0) + '" data-payable-notice="' + (r.noticeNetPay || 0) + '"' + (ok ? "" : " disabled") + " /></td>" +
        "<td>" + (i + 1) + "</td><td><strong>" + esc(r.empCode) + "</strong></td>" +
        '<td class="yk-td-left"><div class="yk-emp-name">' + esc(r.empName) + '</div><div class="yk-emp-desig">' + esc(r.desigName) + "</div></td>" +
        '<td class="yk-td-left">' + esc(r.secName) + "</td><td>" + esc(r.joiningDateDisp || "-") + "</td>" +
        "<td>" + (!locked ? dateInputHtml({ small: true, cls: "yk-sel-lwd", dataAttr: ' data-emp-id="' + r.empId + '"', value: r.lwdDisp || r.lwdIso }) : esc(r.lwdDisp || isoToDmy(r.lwdIso) || "-")) + "</td>" +
        '<td class="yk-cell-yrs">' + esc(fmtSvc(r.serviceYears, r.serviceMonths)) + '</td>' +
        '<td class="yk-td-right">' + fmtBasic(r.abasic, r.deptType) + '</td>' +
        '<td class="yk-cell-days">' + esc(daysDisp) + "</td>" +
        '<td class="yk-td-right yk-cell-pay"><strong>' + fmt(r.payableAmt) + '</strong></td>' +
        '<td class="yk-td-right yk-cell-pay2"><strong>' + fmt(r.opt2PayableAmt) + '</strong></td>' +
        '<td class="yk-td-right yk-cell-pay-notice"><strong>' + fmt(r.noticeNetPay) + '</strong></td>' +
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
    var p = parseDateStr(inp.value);
    if (!p) { toast("warn", "Please enter date in DD-MON-YYYY format (e.g. 14-DEC-2026)."); return; }
    inp.value = p.dmy;
    r.lwdIso = p.iso; r.lwdDisp = p.dmy;
    var c = calcBenefit(r.joiningDateDisp || r.joiningDateIso, p.dmy, r.abasic);
    r.serviceMonths = c.months; r.serviceYears = c.years; r.entitledDays = c.days;
    r.payableAmt = c.opt1Payable; r.opt2PayableAmt = c.opt2Payable; r.noticeNetPay = c.noticeNetPay;
    tr.querySelector(".yk-cell-yrs").textContent = fmtSvc(c.years, c.months);
    tr.querySelector(".yk-cell-days").textContent = String(c.days);
    tr.querySelector(".yk-cell-pay").innerHTML = "<strong>" + fmt(c.opt1Payable) + "</strong>";
    tr.querySelector(".yk-cell-pay2").innerHTML = "<strong>" + fmt(c.opt2Payable) + "</strong>";
    tr.querySelector(".yk-cell-pay-notice").innerHTML = "<strong>" + fmt(c.noticeNetPay) + "</strong>";
    var chk = tr.querySelector(".yk-sel-chk"), st = tr.querySelector(".yk-cell-status");
    var err = c.dateErr ? "LWD < Joining Date" : Number(r.abasic) <= 0 ? "Basic Salary = 0" : "";
    if (err) {
      r.checkState = "INELIGIBLE"; r.checkReason = err;
      chk.checked = false; chk.disabled = true; chk.dataset.payable = "0"; chk.dataset.payableOpt2 = "0"; chk.dataset.payableNotice = "0";
      st.innerHTML = '<span class="yk-badge yk-b-red">' + esc(err) + "</span>";
      tr.className = "yk-row-inelig";
    } else if (c.months < 3) {
      r.checkState = "NOTICE_ONLY"; r.checkReason = "Notice Pay Only (< 3 Mon)";
      chk.disabled = false; chk.dataset.payable = "0"; chk.dataset.payableOpt2 = "0"; chk.dataset.payableNotice = String(c.noticeNetPay);
      st.innerHTML = '<span class="yk-badge yk-b-purple">' + esc(r.checkReason) + "</span>";
      tr.className = "";
    } else {
      r.checkState = "ELIGIBLE"; r.checkReason = c.years === 0 ? "Eligible (3-11 Mon)" : "Eligible (Active)";
      chk.disabled = false; chk.dataset.payable = String(c.opt1Payable); chk.dataset.payableOpt2 = String(c.opt2Payable); chk.dataset.payableNotice = String(c.noticeNetPay);
      st.innerHTML = '<span class="yk-badge yk-b-green">' + esc(r.checkReason) + "</span>";
      tr.className = "";
    }
    updateSelSum();
  }

  function updateSelSum() {
    var boxes = document.querySelectorAll("#yk-tbody-select .yk-sel-chk:checked"), tot1 = 0, tot2 = 0, totN = 0;
    boxes.forEach(function (b) {
      tot1 += Number(b.dataset.payable || 0);
      tot2 += Number(b.dataset.payableOpt2 || 0);
      totN += Number(b.dataset.payableNotice || 0);
    });
    txt("yk-sel-count", String(boxes.length));
    txt("yk-sel-payable", fmt(tot1));
    txt("yk-sel-payable-opt2", fmt(tot2));
    txt("yk-sel-payable-notice", fmt(totN));
    if ($("yk-btn-save-queue")) $("yk-btn-save-queue").disabled = !boxes.length;
  }

  function saveSelected() {
    var boxes = document.querySelectorAll("#yk-tbody-select .yk-sel-chk:checked");
    if (!boxes.length) return toast("warn", "Please select at least one eligible active employee.");
    var f01 = [], f02 = [], f03 = [], f04 = [], sep = val("yk-ended-status");
    boxes.forEach(function (b) {
      var tr = b.closest("tr");
      f01.push(b.value);
      f02.push((tr.querySelector(".yk-sel-lwd") && tr.querySelector(".yk-sel-lwd").value) || todayDmy());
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
    if (tb) tb.innerHTML = '<tr><td colspan="16" class="yk-empty">Loading Service Benefit Queue...</td></tr>';
    ajax({ x01: "LOAD_QUEUE", x02: val("yk-dpt-id"), x03: val("yk-emp-id"), x04: val("yk-q-status") || "ACTIVE_QUEUE", x05: val("yk-dsg-id") }, function (r) {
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
      tb.innerHTML = '<tr><td colspan="16" class="yk-empty">No employees in the Service Benefit Queue for this filter.</td></tr>';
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
        '<td><input type="checkbox" class="yk-q-chk" value="' + r.empId + '" data-payable="' + r.payableAmt + '" data-payable-opt2="' + (r.opt2PayableAmt || 0) + '" data-payable-notice="' + (r.noticeNetPay || 0) + '"' + (canApply ? "" : " disabled") + " /></td>" +
        "<td>" + (i + 1) + "</td><td><strong>" + esc(r.empCode) + "</strong></td>" +
        '<td class="yk-td-left"><div class="yk-emp-name">' + esc(r.empName) + '</div><div class="yk-emp-desig">' + esc(r.desigName) + "</div></td>" +
        '<td class="yk-td-left">' + esc(r.secName) + "</td><td>" + esc(r.joiningDateDisp || "-") + "</td>" +
        "<td>" + (canEdit ? dateInputHtml({ small: true, cls: "yk-q-lwd", value: r.lwdDisp || r.lwdIso }) : esc(r.lwdDisp || "-")) + "</td>" +
        '<td class="yk-q-yrs">' + esc(fmtSvc(r.serviceYears, r.serviceMonths)) + '</td><td class="yk-td-right">' + fmtBasic(r.abasic, r.deptType) + '</td>' +
        '<td class="yk-td-right yk-q-pay"><strong>' + fmt(r.payableAmt) + "</strong></td>" +
        '<td class="yk-td-right yk-q-pay2"><strong>' + fmt(r.opt2PayableAmt) + "</strong></td>" +
        '<td class="yk-td-right yk-q-pay-notice"><strong>' + fmt(r.noticeNetPay) + "</strong></td>" +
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
    var boxes = document.querySelectorAll("#yk-tbody-queue .yk-q-chk:checked"), tot1 = 0, tot2 = 0, totN = 0;
    boxes.forEach(function (b) {
      tot1 += Number(b.dataset.payable || 0);
      tot2 += Number(b.dataset.payableOpt2 || 0);
      totN += Number(b.dataset.payableNotice || 0);
    });
    txt("yk-q-count", String(boxes.length));
    txt("yk-q-payable", fmt(tot1));
    txt("yk-q-payable-opt2", fmt(tot2));
    txt("yk-q-payable-notice", fmt(totN));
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
      title: "Confirm Final Submit (All Options)",
      body: "<p>Final Submit Service Benefit (<strong>Option 1 + Option 2</strong>) &amp; <strong>Notice Pay (2 Months Basic)</strong> for <strong>" + ids.length + '</strong> active employee(s)?</p><p style="color:#b91c1c;margin-top:8px;"><strong>Warning:</strong> Final submitted records are permanently locked and cannot be deleted or edited.</p>',
      okText: "Final Submit & Lock", okCls: "yk-btn-primary",
      onOk: function () { closeModal(); run(); }
    });
  }

  /* ---- TAB 3: Processed Benefits ---- */
  function loadBenefits() {
    var tb = $("yk-tbody-benefits");
    if (tb) tb.innerHTML = '<tr><td colspan="19" class="yk-empty">Loading processed benefits...</td></tr>';
    ajax({ x01: "LOAD_BENEFITS", x02: val("yk-dpt-id"), x03: val("yk-emp-id"), x04: val("yk-dsg-id") }, function (r) {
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
      tb.innerHTML = '<tr><td colspan="19" class="yk-empty">No processed Service Benefit &amp; Notice Pay records found.</td></tr>';
      return;
    }
    var h = "";
    list.forEach(function (r, i) {
      var nm = esc(r.empCode + " - " + r.empName);
      var paySummary = "Opt 1: " + fmt(r.payableAmt) + " / Opt 2: " + fmt(r.opt2PayableAmt) + " / Notice Pay: " + fmt(r.noticeNetPay);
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
        '<td class="yk-td-right">' + fmtBasic(r.abasic, r.deptType) + "</td><td>" + esc(daysDisp) + "</td>" +
        '<td class="yk-td-right">' + fmt(r.totalBenefit) + '</td><td class="yk-td-right"><strong>' + fmt(r.payableAmt) + "</strong></td>" +
        '<td class="yk-td-right">' + fmt(r.opt2TotalBenefit) + '</td><td class="yk-td-right"><strong>' + fmt(r.opt2PayableAmt) + "</strong></td>" +
        '<td class="yk-td-right">' + fmt(r.noticeTotalSalary) + '</td><td class="yk-td-right"><strong>' + fmt(r.noticeNetPay) + "</strong></td>" +
        "<td>" + esc(r.paidDateDisp || "-") + '</td><td><div class="yk-row-actions">' + act + "</div></td></tr>";
    });
    tb.innerHTML = h;
  }

  function refreshAll() {
    loadDashboard();
    loadQueue();
    loadBenefits();
    if (val("yk-dpt-id") || val("yk-dsg-id") || val("yk-emp-id")) loadActive();
  }

  function resetFilters() {
    if (S.lovs["yk-dpt-id"]) S.lovs["yk-dpt-id"].setValue("", false);
    if (S.lovs["yk-dsg-id"]) S.lovs["yk-dsg-id"].setValue("", false);
    if (S.lovs["yk-emp-id"]) S.lovs["yk-emp-id"].setValue("", false);
    if (S.lovs["yk-ended-status"]) S.lovs["yk-ended-status"].setValue("", false);
    loadEmpLov("", "", true);
    loadDashboard();
    loadQueue();
    loadBenefits();
    S.activeRows = [];
    renderActive();
  }

  function bindEvents() {
    var root = $("yk-sb-app");
    if (!root || root.dataset.bound === "1") return;
    root.dataset.bound = "1";

    /* Upgrade filter selects into Inline-Search Popup LOVs */
    createSearchLov("yk-dpt-id", {
      placeholder: "-- All Departments / Sections --",
      searchPlaceholder: "Search department or section...",
      countInPlaceholder: true
    });
    createSearchLov("yk-dsg-id", {
      placeholder: "-- All Designations --",
      searchPlaceholder: "Search designation...",
      countInPlaceholder: true
    });
    createSearchLov("yk-emp-id", {
      placeholder: "-- All Active Employees --",
      searchPlaceholder: "Search card no, name, designation, section...",
      countInPlaceholder: true,
      maxRender: 150
    });
    createSearchLov("yk-ended-status", {
      placeholder: "-- Optional --",
      searchPlaceholder: "Search separation type..."
    });

    document.addEventListener("click", function (e) {
      if (openLov && !e.target.closest(".yk-lov")) openLov.close(false);
    });
    /* Sync DD-MON-YYYY text inputs with attached native calendar pickers */
    root.addEventListener("change", function (e) {
      if (e.target.classList.contains("yk-date-native")) {
        var wrap = e.target.closest(".yk-date-wrap");
        var txtInp = wrap && wrap.querySelector(".yk-date-inp");
        if (txtInp && e.target.value) {
          txtInp.value = isoToDmy(e.target.value);
          txtInp.dispatchEvent(new Event("change", { bubbles: true }));
        }
      } else if (e.target.classList.contains("yk-date-inp")) {
        var p = parseDateStr(e.target.value);
        if (p) {
          e.target.value = p.dmy;
          var w2 = e.target.closest(".yk-date-wrap");
          var nat = w2 && w2.querySelector(".yk-date-native");
          if (nat) nat.value = p.iso;
        }
      }
    });
    root.querySelectorAll(".yk-field label[for]").forEach(function (lbl) {
      var lov = S.lovs[lbl.getAttribute("for")];
      if (lov) lbl.addEventListener("click", function (e) { e.preventDefault(); lov.open(); });
    });

    root.querySelectorAll(".yk-tab").forEach(function (t) {
      t.addEventListener("click", function () { switchTab(t.dataset.tab); });
    });
    $("yk-btn-refresh-all").addEventListener("click", refreshAll);
    $("yk-dpt-id").addEventListener("change", function () {
      var dpt = this.value;
      if (S.lovs["yk-dsg-id"]) S.lovs["yk-dsg-id"].setValue("", false);
      if (S.lovs["yk-emp-id"]) S.lovs["yk-emp-id"].setValue("", false);
      loadEmpLov(dpt, "", true);
      loadDashboard(); loadQueue(); loadBenefits();
      if (dpt) loadActive(); else { S.activeRows = []; renderActive(); }
    });
    $("yk-dsg-id").addEventListener("change", function () {
      var dpt = val("yk-dpt-id"), dsg = this.value;
      if (S.lovs["yk-emp-id"]) S.lovs["yk-emp-id"].setValue("", false);
      loadEmpLov(dpt, dsg, false);
      loadDashboard(); loadQueue(); loadBenefits();
      if (dpt || dsg) loadActive(); else { S.activeRows = []; renderActive(); }
    });
    $("yk-emp-id").addEventListener("change", function () {
      loadDashboard(); loadQueue(); loadBenefits();
      if (this.value || val("yk-dpt-id") || val("yk-dsg-id")) loadActive();
      else { S.activeRows = []; renderActive(); }
    });
    $("yk-default-lwd").addEventListener("change", function () {
      if (val("yk-dpt-id") || val("yk-dsg-id") || val("yk-emp-id")) loadActive();
    });
    $("yk-btn-load-active").addEventListener("click", function () { switchTab("select"); loadActive(); });
    if ($("yk-btn-reset-filters")) $("yk-btn-reset-filters").addEventListener("click", resetFilters);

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
        var p = parseDateStr(e.target.value);
        if (!p) { toast("warn", "Please enter date in DD-MON-YYYY format (e.g. 14-DEC-2026)."); return; }
        e.target.value = p.dmy;
        var r = S.queueRows.find(function (x) { return x.sbEmpId === Number(tr.dataset.sbEmpId); });
        if (r) {
          var c = calcBenefit(r.joiningDateDisp || r.joiningDateIso, p.dmy, r.abasic);
          tr.querySelector(".yk-q-yrs").textContent = fmtSvc(c.years, c.months);
          tr.querySelector(".yk-q-pay").innerHTML = "<strong>" + fmt(c.opt1Payable) + "</strong>";
          tr.querySelector(".yk-q-pay2").innerHTML = "<strong>" + fmt(c.opt2Payable) + "</strong>";
          tr.querySelector(".yk-q-pay-notice").innerHTML = "<strong>" + fmt(c.noticeNetPay) + "</strong>";
          var chk = tr.querySelector(".yk-q-chk");
          if (chk) { chk.dataset.payable = String(c.opt1Payable); chk.dataset.payableOpt2 = String(c.opt2Payable); chk.dataset.payableNotice = String(c.noticeNetPay); }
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
          title: "Final Submit (All Options)", okText: "Final Submit", okCls: "yk-btn-success",
          body: "<p>Promote <strong>" + esc(bf.dataset.name) + '</strong> to <strong>FINAL</strong> (locks Option 1, Option 2 &amp; Notice Pay)?</p><p style="color:#b91c1c;margin-top:8px;">Once finalized, it is locked permanently.</p>',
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
            '<div class="yk-field"><label for="yk-m-pdate">Payment Date</label>' + dateInputHtml({ id: "yk-m-pdate", value: todayDmy() }) + "</div>" +
            '<div class="yk-field"><label for="yk-m-prem">Payment Remarks</label><input type="text" id="yk-m-prem" class="yk-control" maxlength="400" placeholder="Optional note" /></div>',
          onOk: function () {
            var p = parseDateStr(val("yk-m-pdate"));
            var pd = p ? p.dmy : todayDmy(), pr = val("yk-m-prem");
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
    document.addEventListener("keydown", function (e) {
      if (e.key === "Escape") {
        if (openLov) openLov.close(true);
        else closeModal();
      }
    });
  }

  return {
    init: function () { bindEvents(); loadEmpLov("", "", true); loadDashboard(); loadQueue(); loadBenefits(); },
    refreshAll: refreshAll,
    switchTab: switchTab
  };
})();
