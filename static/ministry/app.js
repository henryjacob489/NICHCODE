const $ = (id) => document.getElementById(id);
const store = {
  get key() { return localStorage.getItem('ministryKey') || ''; },
  set key(value) { localStorage.setItem('ministryKey', value); },
};

let rows = [];

function log(message) {
  const line = `${new Date().toLocaleTimeString()}  ${message}`;
  $('log').textContent = `${line}\n${$('log').textContent}`.slice(0, 3000);
}

async function api(path) {
  const response = await fetch(path, {
    headers: { 'X-Ministry-Key': store.key },
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    const detail = body.detail;
    throw new Error(typeof detail === 'string' ? detail : JSON.stringify(detail ?? body));
  }
  return body;
}

function setStatus(text, ok = false) {
  $('status').textContent = text;
  $('status').classList.toggle('ok', ok);
}

function renderSummary(summary) {
  $('stats').hidden = false;
  $('statSchools').textContent = summary.schools;
  $('statTeachers').textContent = summary.teachers;
  $('statProvided').textContent = summary.trcn_provided;
  $('statMissing').textContent = summary.trcn_missing;
  $('statRate').textContent = `${summary.compliance_rate}%`;
}

function renderRows() {
  const body = document.querySelector('#register tbody');
  body.innerHTML = '';
  $('empty').hidden = rows.length > 0;

  for (const row of rows) {
    const tr = document.createElement('tr');
    const pill = row.status === 'provided'
      ? '<span class="pill ok">provided</span>'
      : '<span class="pill bad">missing</span>';
    tr.innerHTML = `
      <td>${row.school_name}</td>
      <td><code>${row.school_code}</code></td>
      <td>${row.teacher_name}</td>
      <td>${row.trcn || '<span class="muted">—</span>'}</td>
      <td>${pill}</td>`;
    body.appendChild(tr);
  }
}

function query() {
  const params = new URLSearchParams();
  const q = $('q').value.trim();
  const status = $('statusFilter').value;
  const school = $('schoolFilter').value.trim();
  if (q) params.set('q', q);
  if (status) params.set('status', status);
  if (school) params.set('school_code', school);
  const suffix = params.toString();
  return suffix ? `?${suffix}` : '';
}

async function load() {
  try {
    const summary = await api('/ministry/summary');
    rows = await api(`/ministry/trcn${query()}`);
    renderSummary(summary);
    renderRows();
    setStatus(`connected · ${rows.length} row(s)`, true);
  } catch (error) {
    setStatus('not connected');
    log(`could not load the register: ${error.message}`);
  }
}

function connect() {
  store.key = $('ministryKey').value.trim();
  load();
}

function downloadCsv() {
  const header = ['School', 'School code', 'Teacher', 'TRCN number', 'Status'];
  const escape = (value) => `"${String(value ?? '').replaceAll('"', '""')}"`;
  const lines = [header.map(escape).join(',')];
  for (const row of rows) {
    lines.push([row.school_name, row.school_code, row.teacher_name, row.trcn, row.status]
      .map(escape)
      .join(','));
  }
  const blob = new Blob([lines.join('\r\n')], { type: 'text/csv;charset=utf-8' });
  const link = document.createElement('a');
  link.href = URL.createObjectURL(blob);
  link.download = `trcn-register-${new Date().toISOString().slice(0, 10)}.csv`;
  link.click();
  URL.revokeObjectURL(link.href);
  log(`downloaded ${rows.length} row(s) as CSV`);
}

document.addEventListener('DOMContentLoaded', () => {
  if (store.key) {
    $('ministryKey').value = store.key;
    load();
  }

  $('connect').addEventListener('click', connect);
  $('refresh').addEventListener('click', load);
  $('export').addEventListener('click', downloadCsv);

  let timer = null;
  const debounced = () => {
    clearTimeout(timer);
    timer = setTimeout(load, 250);
  };
  $('q').addEventListener('input', debounced);
  $('schoolFilter').addEventListener('input', debounced);
  $('statusFilter').addEventListener('change', load);
});
