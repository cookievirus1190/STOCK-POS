(() => {
  'use strict';

  const STORAGE_KEY = 'simple_pos_owner_credentials_v1';
  const REFRESH_INTERVAL_MS = 60 * 1000;
  const STALE_MINUTES_THRESHOLD = 30;

  // State
  let credentials = null;
  let summaryData = null;
  let selectedRangeDays = 7; // 7 | 30
  let stockFilter = 'all'; // 'all' | 'alerts'
  let stockSearch = '';
  let topItemsScope = 'today'; // 'today' | 'recent'
  let expandedReceiptIds = new Set();
  let refreshTimer = null;
  let deferredInstallPrompt = null;

  // Elements
  const elHeaderShopName = document.getElementById('header-shop-name');
  const elBtnInstall = document.getElementById('btn-install');
  const elBtnRefresh = document.getElementById('btn-refresh');
  const elBtnLogout = document.getElementById('btn-logout');
  const elSyncBanner = document.getElementById('sync-banner');
  const elSyncText = document.getElementById('sync-text');

  const elLoginView = document.getElementById('login-view');
  const elLoginForm = document.getElementById('login-form');
  const elLoginError = document.getElementById('login-error');
  const elInputShopCode = document.getElementById('input-shop-code');
  const elInputOwnerPin = document.getElementById('input-owner-pin');
  const elInputSupabaseUrl = document.getElementById('input-supabase-url');
  const elInputAnonKey = document.getElementById('input-anon-key');
  const elConnDetails = document.getElementById('connection-details');
  const elBtnConnect = document.getElementById('btn-connect');

  const elDashboardView = document.getElementById('dashboard-view');
  const elDashError = document.getElementById('dash-error');
  const elKpiTodayTotal = document.getElementById('kpi-today-total');
  const elKpiTodayEodBadge = document.getElementById('kpi-today-eod-badge');
  const elKpiTodayDate = document.getElementById('kpi-today-date');
  const elKpiTodayCount = document.getElementById('kpi-today-count');
  const elKpiTodayPayments = document.getElementById('kpi-today-payments');
  const elKpi7dTotal = document.getElementById('kpi-7d-total');
  const elKpi7dAvg = document.getElementById('kpi-7d-avg');
  const elKpiStockAlertsCard = document.getElementById('kpi-stock-alerts-card');
  const elKpiStockAlerts = document.getElementById('kpi-stock-alerts');
  const elKpiStockAlertsSub = document.getElementById('kpi-stock-alerts-sub');
  const elBtnTopToday = document.getElementById('btn-top-today');
  const elBtnTopRecent = document.getElementById('btn-top-recent');
  const elTopItemsSub = document.getElementById('top-items-sub');
  const elTopItemsList = document.getElementById('top-items-list');
  const elEodSummaryText = document.getElementById('eod-summary-text');
  const elEodList = document.getElementById('eod-list');

  const elBtnRange7 = document.getElementById('btn-range-7');
  const elBtnRange30 = document.getElementById('btn-range-30');
  const elRangeSummaryText = document.getElementById('range-summary-text');
  const elDailyChart = document.getElementById('daily-chart');
  const elDailyList = document.getElementById('daily-list');

  const elStockSection = document.getElementById('stock-section');
  const elStockSearch = document.getElementById('stock-search');
  const elBtnStockAll = document.getElementById('btn-stock-all');
  const elBtnStockAlerts = document.getElementById('btn-stock-alerts');
  const elStockSummaryText = document.getElementById('stock-summary-text');
  const elStockList = document.getElementById('stock-list');

  const elReceiptsList = document.getElementById('receipts-list');
  const elFooterShopCode = document.getElementById('footer-shop-code');

  // Formatting Helpers (pure integer centavos & qty_milli)
  function formatPhpCents(cents) {
    const n = Number(cents || 0);
    const neg = n < 0 ? '-' : '';
    const abs = Math.abs(Math.trunc(n));
    const whole = Math.floor(abs / 100).toLocaleString('en-PH');
    const frac = String(abs % 100).padStart(2, '0');
    return `${neg}₱${whole}.${frac}`;
  }

  function formatQtyMilli(milli, unitType, fixedKgDecimals = false) {
    const n = Number(milli || 0);
    const neg = n < 0 ? '-' : '';
    const abs = Math.abs(Math.trunc(n));
    if (unitType === 'pc') {
      const pcs = Math.floor(abs / 1000);
      return `${neg}${pcs} ${pcs === 1 ? 'pc' : 'pcs'}`;
    }
    const kg = Math.floor(abs / 1000);
    const g = abs % 1000;
    if (fixedKgDecimals) {
      return `${neg}${kg}.${String(g).padStart(3, '0')} kg`;
    }
    if (g === 0) return `${neg}${kg} kg`;
    const trimmed = String(g).padStart(3, '0').replace(/0+$/, '');
    return `${neg}${kg}.${trimmed} kg`;
  }

  function formatSyncTimestamp(isoStr) {
    if (!isoStr) return { label: 'Data as of Never', stale: true };
    const dt = new Date(isoStr);
    if (Number.isNaN(dt.getTime())) {
      return { label: `Data as of ${isoStr}`, stale: false };
    }
    const diffMs = Date.now() - dt.getTime();
    const diffMins = Math.max(0, Math.floor(diffMs / 60000));
    let rel;
    if (diffMins < 1) rel = 'just now';
    else if (diffMins < 60) rel = `${diffMins}m ago`;
    else if (diffMins < 1440) rel = `${Math.floor(diffMins / 60)}h ${diffMins % 60}m ago`;
    else rel = `${Math.floor(diffMins / 1440)}d ago`;

    const formatted = dt.toLocaleString('en-PH', {
      timeZone: 'Asia/Manila',
      month: 'short',
      day: '2-digit',
      year: 'numeric',
      hour: '2-digit',
      minute: '2-digit',
    });

    const stale = diffMins >= STALE_MINUTES_THRESHOLD;
    return {
      label: `Data as of ${formatted} (${rel})${stale ? ' — Tablet may be offline' : ''}`,
      stale,
    };
  }

  function formatReceiptTime(isoStr) {
    const dt = new Date(isoStr);
    if (Number.isNaN(dt.getTime())) return isoStr || '';
    return dt.toLocaleString('en-PH', {
      timeZone: 'Asia/Manila',
      month: 'short',
      day: '2-digit',
      hour: '2-digit',
      minute: '2-digit',
    });
  }

  function escapeHtml(str) {
    return String(str ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  // Storage & QR URL Parameter Parsing
  function loadStoredCredentials() {
    try {
      const raw = localStorage.getItem(STORAGE_KEY);
      return raw ? JSON.parse(raw) : null;
    } catch (_) {
      return null;
    }
  }

  function saveCredentials(creds) {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(creds));
  }

  function clearCredentials() {
    localStorage.removeItem(STORAGE_KEY);
  }

  function parseQrQueryParams() {
    const params = new URLSearchParams(window.location.search);
    const shop = (params.get('shop') || '').trim().toUpperCase();
    const url = (params.get('url') || '').trim();
    const anon = (params.get('anon') || '').trim();
    const pin = (params.get('pin') || '').trim();

    if (shop || url || anon || pin) {
      // Clean sensitive/long query parameters from address bar after reading
      const cleanUrl = window.location.origin + window.location.pathname;
      window.history.replaceState({}, document.title, cleanUrl);
    }
    return { shop, url, anon, pin };
  }

  // API Call to Supabase RPC `owner_summary(shop_code, owner_pin)`
  async function fetchOwnerSummary(creds) {
    const baseUrl = creds.supabaseUrl.trim().replace(/\/+$/, '');
    const endpoint = `${baseUrl}/rest/v1/rpc/owner_summary`;
    const apiKey = creds.anonKey.trim();
    const headers = {
      'Content-Type': 'application/json',
      apikey: apiKey,
    };
    // Legacy JWT anon keys (eyJ...) double as Bearer tokens;
    // new sb_publishable_* keys must be sent in the apikey header only.
    if (apiKey.startsWith('eyJ')) {
      headers.Authorization = `Bearer ${apiKey}`;
    }

    const response = await fetch(endpoint, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        shop_code: creds.shopCode.trim().toUpperCase(),
        owner_pin: creds.ownerPin.trim(),
      }),
    });

    if (!response.ok) {
      let msg = `Connection error (HTTP ${response.status})`;
      try {
        const errJson = await response.json();
        if (errJson && errJson.message) {
          msg = errJson.message;
        }
      } catch (_) {}
      throw new Error(msg);
    }

    return response.json();
  }

  // Rendering
  function renderDashboard(data) {
    summaryData = data;
    elHeaderShopName.textContent = data.shop_name || 'Simple POS';
    elFooterShopCode.textContent = data.shop_code || credentials.shopCode;

    // Sync freshness banner
    const syncInfo = formatSyncTimestamp(data.last_synced_at);
    elSyncText.textContent = syncInfo.label;
    elSyncBanner.classList.remove('hidden');
    elSyncBanner.classList.toggle('stale', syncInfo.stale);

    // Today's KPIs
    const today = data.today || {};
    elKpiTodayTotal.textContent = formatPhpCents(today.total_cents || 0);
    const isClosed = Boolean(today.is_closed);
    if (elKpiTodayEodBadge) {
      elKpiTodayEodBadge.textContent = isClosed ? 'LOCKED EOD' : 'OPEN';
      elKpiTodayEodBadge.className = `badge ${isClosed ? 'low' : 'ok'}`;
    }
    elKpiTodayDate.textContent = `Business Date: ${today.business_date || '—'}${
      isClosed && today.closure_note ? ` • Note: ${today.closure_note}` : ''
    }`;
    const voidNote = today.voided_count > 0 ? ` (${today.voided_count} voided)` : '';
    elKpiTodayCount.textContent = `${today.sales_count || 0}${voidNote}`;
    elKpiTodayPayments.textContent =
      `Cash ${formatPhpCents(today.cash_cents || 0)} • GCash ${formatPhpCents(today.gcash_cents || 0)}`;

    // 7-day KPI
    const r7 = data.range_7d || {};
    const total7d = Number(r7.total_cents || 0);
    if (elKpi7dTotal) elKpi7dTotal.textContent = formatPhpCents(total7d);
    if (elKpi7dAvg) {
      elKpi7dAvg.textContent = `Avg ${formatPhpCents(Math.round(total7d / 7))} / day`;
    }

    // Stock alerts KPI
    const allStock = Array.isArray(data.stock) ? data.stock : [];
    const alertsCount = allStock.filter(
      (i) => Boolean(i.is_out) || Number(i.stock_milli) <= 0 || Boolean(i.is_low)
    ).length;
    if (elKpiStockAlerts) elKpiStockAlerts.textContent = String(alertsCount);
    if (elKpiStockAlertsSub) {
      elKpiStockAlertsSub.textContent =
        alertsCount === 0
          ? 'All items well stocked'
          : `Tap to view ${alertsCount} low / out`;
    }

    renderTopItems();
    renderDayClosures();
    renderDailySales();
    renderStockList();
    renderRecentReceipts();
  }

  function renderTopItems() {
    if (!summaryData || !elTopItemsList) return;
    if (elBtnTopToday) elBtnTopToday.classList.toggle('active', topItemsScope === 'today');
    if (elBtnTopRecent) elBtnTopRecent.classList.toggle('active', topItemsScope === 'recent');

    const sales = Array.isArray(summaryData.recent_sales)
      ? summaryData.recent_sales
      : [];
    const todayDate = (summaryData.today && summaryData.today.business_date) || '';
    const filteredSales = sales.filter((s) => {
      if (s.status !== 'completed') return false;
      if (topItemsScope === 'today' && todayDate) {
        return s.business_date === todayDate;
      }
      return true;
    });

    const map = new Map();
    for (const sale of filteredSales) {
      const items = Array.isArray(sale.items) ? sale.items : [];
      for (const li of items) {
        const name = String(li.name_snapshot || 'Item').trim();
        const unitType = li.unit_type || 'pc';
        const key = `${name}::${unitType}`;
        const prev = map.get(key) || { name, unitType, qtyMilli: 0, revenueCents: 0 };
        prev.qtyMilli += Number(li.qty_milli || 0);
        prev.revenueCents += Number(li.line_total_cents || 0);
        map.set(key, prev);
      }
    }

    const top = [...map.values()]
      .sort((a, b) => b.revenueCents - a.revenueCents)
      .slice(0, 8);

    if (elTopItemsSub) {
      elTopItemsSub.textContent =
        topItemsScope === 'today'
          ? `Today's best sellers (${filteredSales.length} sales)`
          : `Across latest ${filteredSales.length} synced sales`;
    }

    if (top.length === 0) {
      elTopItemsList.innerHTML = `<div class="muted">${
        topItemsScope === 'today'
          ? 'No completed sales synced for today yet.'
          : 'No completed sales synced yet.'
      }</div>`;
      return;
    }

    elTopItemsList.innerHTML = top
      .map(
        (item, idx) => `
        <div class="stock-row">
          <div class="stock-left">
            <span class="top-rank">${idx + 1}</span>
            <div>
              <div class="stock-title">${escapeHtml(item.name)}</div>
              <div class="stock-sub">${escapeHtml(
                formatQtyMilli(item.qtyMilli, item.unitType, item.unitType === 'kg')
              )} sold</div>
            </div>
          </div>
          <div class="stock-right">
            <div class="stock-qty" style="color: var(--brand-blue);">${formatPhpCents(
              item.revenueCents
            )}</div>
          </div>
        </div>
      `
      )
      .join('');
  }

  function renderDayClosures() {
    if (!summaryData || !elEodList) return;
    const closures = Array.isArray(summaryData.day_closures)
      ? summaryData.day_closures
      : [];

    if (elEodSummaryText) {
      elEodSummaryText.textContent =
        closures.length > 0
          ? `${closures.length} locked business ${closures.length === 1 ? 'day' : 'days'}`
          : 'No days locked via End-of-Day yet';
    }

    if (closures.length === 0) {
      elEodList.innerHTML = `<div class="muted">When the cashier taps "End Day" on the tablet, locked daily totals appear here.</div>`;
      return;
    }

    elEodList.innerHTML = closures
      .map((c) => {
        const closedTime = formatReceiptTime(c.closed_at);
        const noteHtml = c.note
          ? `<div class="stock-sub">Note: ${escapeHtml(c.note)}</div>`
          : '';
        return `
          <div class="stock-row">
            <div>
              <div class="stock-title">
                <span class="badge low">LOCKED</span>${escapeHtml(c.business_date)}
              </div>
              <div class="stock-sub">
                ${c.completed_sales_count || 0} sales (${c.voided_sales_count || 0} voided) • Cash ${formatPhpCents(c.cash_cents)} • GCash ${formatPhpCents(c.gcash_cents)} • Closed ${escapeHtml(closedTime)}
              </div>
              ${noteHtml}
            </div>
            <div class="stock-qty" style="color: var(--green);">${formatPhpCents(c.total_sales_cents)}</div>
          </div>
        `;
      })
      .join('');
  }

  function renderDailySales() {
    if (!summaryData) return;
    const allDays = Array.isArray(summaryData.daily_sales)
      ? summaryData.daily_sales
      : [];
    const slice = selectedRangeDays === 7 ? allDays.slice(-7) : allDays.slice(-30);
    const rangeObj =
      selectedRangeDays === 7 ? summaryData.range_7d : summaryData.range_30d;

    elBtnRange7.classList.toggle('active', selectedRangeDays === 7);
    elBtnRange30.classList.toggle('active', selectedRangeDays === 30);

    const rangeTotal = rangeObj ? rangeObj.total_cents : 0;
    const rangeCount = rangeObj ? rangeObj.sales_count : 0;
    elRangeSummaryText.textContent =
      `Last ${selectedRangeDays} days: ${formatPhpCents(rangeTotal)} (${rangeCount} sales)`;

    // Bar chart
    const maxCents = Math.max(1, ...slice.map((d) => Number(d.total_cents || 0)));
    elDailyChart.innerHTML = slice
      .map((d, idx) => {
        const cents = Number(d.total_cents || 0);
        const heightPct = cents > 0 ? Math.max(6, Math.round((cents / maxCents) * 100)) : 2;
        const mmdd = (d.business_date || '').slice(5);
        const showLabel =
          selectedRangeDays === 7 || idx === 0 || idx === slice.length - 1 || idx % 5 === 0;
        return `
          <div class="bar-col" title="${escapeHtml(d.business_date)}: ${formatPhpCents(cents)}">
            <div class="bar-fill ${cents === 0 ? 'zero' : ''}" style="height: ${heightPct}%"></div>
            <span class="bar-label">${showLabel ? escapeHtml(mmdd) : ''}</span>
          </div>
        `;
      })
      .join('');

    // Reverse chronological daily list (non-zero days first or latest 10/30)
    const reversed = [...slice].reverse();
    elDailyList.innerHTML = reversed
      .map(
        (d) => `
        <div class="daily-row">
          <span>${escapeHtml(d.business_date)} <small class="muted">(${d.sales_count || 0} sales)</small></span>
          <strong class="mono">${formatPhpCents(d.total_cents || 0)}</strong>
        </div>
      `
      )
      .join('');
  }

  function renderStockList() {
    if (!summaryData) return;
    const allStock = Array.isArray(summaryData.stock) ? summaryData.stock : [];
    const alertsCount = allStock.filter(
      (i) => Boolean(i.is_out) || Number(i.stock_milli) <= 0 || Boolean(i.is_low)
    ).length;

    elBtnStockAll.classList.toggle('active', stockFilter === 'all');
    elBtnStockAlerts.classList.toggle('active', stockFilter === 'alerts');
    elBtnStockAlerts.textContent = `Low / Out (${alertsCount})`;
    elStockSummaryText.textContent = `${allStock.length} active items • ${alertsCount} low or out`;

    const q = stockSearch.trim().toLowerCase();
    const filtered = allStock.filter((i) => {
      if (stockFilter === 'alerts' && !(i.is_out || Number(i.stock_milli) <= 0 || i.is_low)) {
        return false;
      }
      if (q) {
        const name = String(i.name || '').toLowerCase();
        const cat = String(i.category || '').toLowerCase();
        return name.includes(q) || cat.includes(q);
      }
      return true;
    });

    if (filtered.length === 0) {
      elStockList.innerHTML = `<div class="muted">No items match this filter.</div>`;
      return;
    }

    elStockList.innerHTML = filtered
      .map((item) => {
        const isOut = Boolean(item.is_out) || Number(item.stock_milli) <= 0;
        const isLow = !isOut && Boolean(item.is_low);
        const rowClass = isOut ? 'out' : isLow ? 'low' : '';
        const badgeClass = isOut ? 'out' : isLow ? 'low' : 'ok';
        const badgeLabel = isOut ? 'OUT' : isLow ? 'LOW' : 'OK';
        const qtyStr = formatQtyMilli(item.stock_milli, item.unit_type);
        const unitRate = `${formatPhpCents(item.price_cents)}/${item.unit_type}`;

        const thumbHtml = item.image_base64
          ? `<div class="stock-thumb"><img src="data:image/png;base64,${escapeHtml(item.image_base64)}" alt="${escapeHtml(item.name)}" /></div>`
          : `<div class="stock-thumb placeholder">${item.unit_type === 'kg' ? '⚖️' : '📦'}</div>`;

        return `
          <div class="stock-row ${rowClass}">
            <div class="stock-left">
              ${thumbHtml}
              <div>
                <div class="stock-title">${escapeHtml(item.name)}</div>
                <div class="stock-sub">
                  <span class="badge ${badgeClass}">${badgeLabel}</span>${escapeHtml(qtyStr)} in Stock • ${escapeHtml(item.category || 'General')}
                </div>
              </div>
            </div>
            <div class="stock-right">
              <div class="stock-qty">${escapeHtml(qtyStr)}</div>
              <div class="stock-rate">${unitRate}</div>
            </div>
          </div>
        `;
      })
      .join('');
  }

  function renderRecentReceipts() {
    if (!summaryData) return;
    const sales = Array.isArray(summaryData.recent_sales)
      ? summaryData.recent_sales
      : [];

    if (sales.length === 0) {
      elReceiptsList.innerHTML = `<div class="muted">No sales synced yet.</div>`;
      return;
    }

    elReceiptsList.innerHTML = sales
      .map((sale) => {
        const isVoided = sale.status !== 'completed';
        const isExpanded = expandedReceiptIds.has(sale.id);
        const items = Array.isArray(sale.items) ? sale.items : [];

        const linesHtml = isExpanded
          ? `<div class="receipt-lines">
              ${items
                .map(
                  (li) => `
                  <div class="receipt-line">
                    <span>${escapeHtml(li.name_snapshot)} (${escapeHtml(
                    formatQtyMilli(li.qty_milli, li.unit_type, li.unit_type === 'kg')
                  )} × ${formatPhpCents(li.unit_price_cents)})</span>
                    <strong class="mono">${formatPhpCents(li.line_total_cents)}</strong>
                  </div>`
                )
                .join('')}
              ${
                isVoided && sale.void_reason
                  ? `<div style="color: var(--red-soft);">Void reason: ${escapeHtml(sale.void_reason)}</div>`
                  : ''
              }
            </div>`
          : '';

        return `
          <div class="receipt-card ${isVoided ? 'voided' : ''}" data-sale-id="${escapeHtml(sale.id)}">
            <div class="receipt-top">
              <div>
                <span class="receipt-no">${escapeHtml(sale.receipt_no)}</span>
                ${isVoided ? '<span class="badge out" style="margin-left:6px;">VOIDED</span>' : ''}
              </div>
              <span class="receipt-amt">${formatPhpCents(sale.total_cents)}</span>
            </div>
            <div class="receipt-meta">
              ${escapeHtml(formatReceiptTime(sale.created_at))} • ${escapeHtml(
          String(sale.payment_method || 'cash').toUpperCase()
        )} • ${items.length} ${items.length === 1 ? 'item' : 'items'}
            </div>
            ${linesHtml}
          </div>
        `;
      })
      .join('');
  }

  // Refresh Lifecycle
  async function loadAndShowDashboard(creds, isInitialConnect = false) {
    if (isInitialConnect) {
      elBtnConnect.disabled = true;
      elBtnConnect.textContent = 'CONNECTING...';
      elLoginError.classList.add('hidden');
    } else {
      elBtnRefresh.disabled = true;
    }

    try {
      const data = await fetchOwnerSummary(creds);
      credentials = creds;
      saveCredentials(creds);

      elLoginView.classList.add('hidden');
      elDashboardView.classList.remove('hidden');
      elBtnRefresh.classList.remove('hidden');
      elBtnLogout.classList.remove('hidden');
      elDashError.classList.add('hidden');

      renderDashboard(data);
      startAutoRefresh();
    } catch (err) {
      const msg = err && err.message ? err.message : 'Unable to fetch shop summary.';
      if (isInitialConnect || !summaryData) {
        elLoginError.textContent = msg;
        elLoginError.classList.remove('hidden');
        elLoginView.classList.remove('hidden');
        elDashboardView.classList.add('hidden');
      } else {
        elDashError.textContent = `Refresh failed: ${msg}`;
        elDashError.classList.remove('hidden');
      }
    } finally {
      elBtnConnect.disabled = false;
      elBtnConnect.textContent = 'OPEN DASHBOARD';
      elBtnRefresh.disabled = false;
    }
  }

  function startAutoRefresh() {
    stopAutoRefresh();
    refreshTimer = window.setInterval(() => {
      if (credentials && document.visibilityState === 'visible') {
        loadAndShowDashboard(credentials, false);
      }
    }, REFRESH_INTERVAL_MS);
  }

  function stopAutoRefresh() {
    if (refreshTimer) {
      window.clearInterval(refreshTimer);
      refreshTimer = null;
    }
  }

  function logout() {
    stopAutoRefresh();
    clearCredentials();
    summaryData = null;
    elInputOwnerPin.value = '';
    elSyncBanner.classList.add('hidden');
    elBtnRefresh.classList.add('hidden');
    elBtnLogout.classList.add('hidden');
    elDashboardView.classList.add('hidden');
    elLoginView.classList.remove('hidden');
    elHeaderShopName.textContent = 'Simple POS';
  }

  // Event Listeners
  elLoginForm.addEventListener('submit', (e) => {
    e.preventDefault();
    const creds = {
      shopCode: elInputShopCode.value.trim().toUpperCase(),
      ownerPin: elInputOwnerPin.value.trim(),
      supabaseUrl: elInputSupabaseUrl.value.trim(),
      anonKey: elInputAnonKey.value.trim(),
    };
    if (!creds.supabaseUrl || !creds.anonKey) {
      elConnDetails.open = true;
      elLoginError.textContent = 'Please fill in Supabase Project URL and Anon Key.';
      elLoginError.classList.remove('hidden');
      return;
    }
    loadAndShowDashboard(creds, true);
  });

  elBtnRefresh.addEventListener('click', () => {
    if (credentials) loadAndShowDashboard(credentials, false);
  });

  elBtnLogout.addEventListener('click', logout);

  elBtnRange7.addEventListener('click', () => {
    selectedRangeDays = 7;
    renderDailySales();
  });

  elBtnRange30.addEventListener('click', () => {
    selectedRangeDays = 30;
    renderDailySales();
  });

  elBtnStockAll.addEventListener('click', () => {
    stockFilter = 'all';
    renderStockList();
  });

  elBtnStockAlerts.addEventListener('click', () => {
    stockFilter = 'alerts';
    renderStockList();
  });

  if (elBtnTopToday) {
    elBtnTopToday.addEventListener('click', () => {
      topItemsScope = 'today';
      renderTopItems();
    });
  }

  if (elBtnTopRecent) {
    elBtnTopRecent.addEventListener('click', () => {
      topItemsScope = 'recent';
      renderTopItems();
    });
  }

  if (elKpiStockAlertsCard) {
    elKpiStockAlertsCard.addEventListener('click', () => {
      stockFilter = 'alerts';
      renderStockList();
      if (elStockSection) {
        elStockSection.scrollIntoView({ behavior: 'smooth', block: 'start' });
      }
    });
  }

  if (elStockSearch) {
    elStockSearch.addEventListener('input', (e) => {
      stockSearch = e.target.value || '';
      renderStockList();
    });
  }

  elReceiptsList.addEventListener('click', (e) => {
    const card = e.target.closest('.receipt-card');
    if (!card) return;
    const id = card.getAttribute('data-sale-id');
    if (!id) return;
    if (expandedReceiptIds.has(id)) {
      expandedReceiptIds.delete(id);
    } else {
      expandedReceiptIds.add(id);
    }
    renderRecentReceipts();
  });

  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible' && credentials) {
      loadAndShowDashboard(credentials, false);
    }
  });

  // PWA Install Prompt & Service Worker Registration
  window.addEventListener('beforeinstallprompt', (e) => {
    e.preventDefault();
    deferredInstallPrompt = e;
    elBtnInstall.classList.remove('hidden');
  });

  elBtnInstall.addEventListener('click', async () => {
    if (!deferredInstallPrompt) return;
    deferredInstallPrompt.prompt();
    await deferredInstallPrompt.userChoice;
    deferredInstallPrompt = null;
    elBtnInstall.classList.add('hidden');
  });

  if ('serviceWorker' in navigator) {
    window.addEventListener('load', () => {
      navigator.serviceWorker.register('./sw.js').catch(() => {});
    });
  }

  // Bootstrap
  function init() {
    const defaults = window.SIMPLE_POS_DEFAULTS || {};
    const defaultUrl = String(defaults.supabaseUrl || '').trim();
    const defaultAnon = String(defaults.anonKey || '').trim();
    const hasDefaults = Boolean(defaultUrl && defaultAnon);

    const qr = parseQrQueryParams();
    const stored = loadStoredCredentials();

    const shopCode = qr.shop || (stored && stored.shopCode) || '';
    const supabaseUrl =
      qr.url || (stored && stored.supabaseUrl) || defaultUrl || '';
    const anonKey =
      qr.anon || (stored && stored.anonKey) || defaultAnon || '';
    const ownerPin =
      qr.pin ||
      (stored && (!qr.shop || stored.shopCode === qr.shop)
        ? stored.ownerPin || ''
        : '');

    elInputShopCode.value = shopCode;
    elInputSupabaseUrl.value = supabaseUrl;
    elInputAnonKey.value = anonKey;
    elInputOwnerPin.value = ownerPin;

    // Hide technical connection details completely when baked in at deploy time
    if (hasDefaults) {
      elConnDetails.classList.add('hidden');
      elConnDetails.open = false;
    } else {
      elConnDetails.classList.remove('hidden');
      elConnDetails.open = !(supabaseUrl && anonKey);
    }

    if (shopCode && ownerPin && supabaseUrl && anonKey) {
      loadAndShowDashboard(
        { shopCode, ownerPin, supabaseUrl, anonKey },
        true
      );
    }
  }

  init();
})();

