const $ = (id) => document.getElementById(id);
const store = {
  get key() { return localStorage.getItem('vendorKey') || ''; },
  set key(value) { localStorage.setItem('vendorKey', value); },
};

let selected = null;

function log(message) {
  const logEl = $('log');
  if (logEl) {
    const line = `${new Date().toLocaleTimeString()}  ${message}`;
    logEl.textContent = `${line}\n${logEl.textContent}`.slice(0, 4000);
  }
}

let staffPollInterval = null;

function startStaffPolling(code) {
  stopStaffPolling();
  staffPollInterval = setInterval(async () => {
    if (!selected) return;
    try {
      const teachers = await api(`/vendor/schools/${code}/teachers`);
      renderTeachers(teachers);
      await loadSchools();
    } catch (error) {
    }
  }, 5000);
}

function stopStaffPolling() {
  if (staffPollInterval) {
    clearInterval(staffPollInterval);
    staffPollInterval = null;
  }
}

async function deleteSchool(code) {
  if (!confirm(`Delete school ${code}? This cannot be undone.`)) return;
  try {
    await api(`/vendor/schools/${code}`, { method: 'DELETE' });
    log(`deleted ${code}`);
    if (selected === code) {
      const detailEl = $('detail');
      if (detailEl) detailEl.hidden = true;
      selected = null;
      stopStaffPolling();
    }
    await loadSchools();
  } catch (error) {
    log(`delete failed: ${error.message}`);
  }
}

async function api(path, options = {}) {
  const response = await fetch(path, {
    ...options,
    headers: {
      'Content-Type': 'application/json',
      'X-Vendor-Key': store.key,
      ...(options.headers || {}),
    },
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    const detail = body.detail;
    throw new Error(typeof detail === 'string' ? detail : JSON.stringify(detail ?? body));
  }
  return body;
}

function setStatus(text, ok = false) {
  const statusEl = $('status');
  if (statusEl) {
    statusEl.textContent = text;
    statusEl.classList.toggle('ok', ok);
  }
}

function licenceCell(school) {
  if (school.license_valid) return `<span class="pill ok">${school.license_expires_at.slice(0, 10)}</span>`;
  return `<span class="pill bad">expired ${school.license_expires_at.slice(0, 10)}</span>`;
}

function renderSchools(schools) {
  const body = document.querySelector('#schools tbody');
  if (!body) return;
  body.innerHTML = '';
  const emptyEl = $('empty');
  if (emptyEl) emptyEl.hidden = schools.length > 0;

  for (const school of schools) {
    const row = document.createElement('tr');
    row.innerHTML = `
      <td><code>${school.code}</code></td>
      <td>${school.name}</td>
      <td>${school.type}</td>
      <td>${licenceCell(school)}</td>
      <td>${school.teacher_count}</td>
      <td class="actions">
        <button class="ghost" data-open="${school.code}">Open</button>
        <button class="ghost" data-copy="${school.code}">Copy code</button>
        <button class="ghost danger" data-delete="${school.code}">Delete</button>
      </td>`;
    body.appendChild(row);
  }

  body.querySelectorAll('[data-open]').forEach((button) => {
    button.addEventListener('click', () => openSchool(button.dataset.open));
  });
  body.querySelectorAll('[data-copy]').forEach((button) => {
    button.addEventListener('click', async () => {
      await navigator.clipboard.writeText(button.dataset.copy);
      log(`copied ${button.dataset.copy}`);
    });
  });
  body.querySelectorAll('[data-delete]').forEach((button) => {
    button.addEventListener('click', () => deleteSchool(button.dataset.delete));
  });
}

async function loadSchools() {
  try {
    const schools = await api('/vendor/schools');
    renderSchools(schools);
    setStatus(`connected · ${schools.length} school(s)`, true);
  } catch (error) {
    setStatus('not connected');
    log(`could not load schools: ${error.message}`);
  }
}

async function connect() {
  store.key = $('vendorKey').value.trim();
  try {
    const session = await api('/vendor/session');
    setStatus(`connected · ${session.vendor}`, true);
    log('vendor key accepted');
    initPage();
  } catch (error) {
    setStatus('not connected');
    log(`vendor key refused: ${error.message}`);
  }
}

async function openSchool(code) {
  try {
    const school = await api(`/vendor/schools/${code}`);
    selected = school.code;
    const detailEl = $('detail');
    const detailTitleEl = $('detailTitle');
    if (detailEl) detailEl.hidden = false;
    if (detailTitleEl) detailTitleEl.textContent = `${school.name} · ${school.code}`;
    const renewDaysEl = $('renewDays');
    if (renewDaysEl) renewDaysEl.value = 365;
    const adminUserEl = $('adminUsername');
    if (adminUserEl) adminUserEl.value = school.admin_username;
    const adminPinEl = $('adminPin');
    if (adminPinEl) adminPinEl.value = '********';
    const teachers = await api(`/vendor/schools/${code}/teachers`);
    renderTeachers(teachers);
    if (detailEl) detailEl.scrollIntoView({ behavior: 'smooth' });
    startStaffPolling(code);
  } catch (error) {
    log(`could not open ${code}: ${error.message}`);
  }
}

function renderTeachers(teachers) {
  const list = $('teachers');
  if (!list) return;
  list.innerHTML = '';
  if (!teachers.length) {
    list.innerHTML = '<li class="hint">No staff yet.</li>';
    return;
  }
  for (const teacher of teachers) {
    const item = document.createElement('li');
    item.innerHTML = `
      <span><strong>${teacher.name}</strong> · ${teacher.username}</span>
      <span class="pill ${teacher.trcn_status === 'provided' ? 'ok' : 'warn'}">
        ${teacher.trcn_status === 'provided' ? teacher.trcn : 'TRCN missing'}
      </span>`;
    list.appendChild(item);
  }
}

function initShared() {
  if (store.key) {
    $('vendorKey').value = store.key;
    loadSchools();
  }
  $('connect').addEventListener('click', connect);
}

function initRegisterPage() {
  const createForm = $('createForm');
  if (!createForm) return;

  createForm.addEventListener('submit', async (event) => {
    event.preventDefault();
    try {
      const created = await api('/vendor/schools', {
        method: 'POST',
        body: JSON.stringify({
          name: $('name').value,
          type: $('type').value,
          admin_username: $('adminUser').value,
          admin_pin: $('adminPin').value,
          license_days: Number($('days').value),
        }),
      });
      log(`created ${created.map((s) => s.code).join(', ')}`);
      createForm.reset();
      $('adminUser').value = 'admin';
      $('days').value = 365;
      await loadSchools();
    } catch (error) {
      log(`create failed: ${error.message}`);
    }
  });
}

function initSchoolsPage() {
  const refreshBtn = $('refresh');
  if (refreshBtn) refreshBtn.addEventListener('click', loadSchools);

  const renewBtn = $('renew');
  if (renewBtn) {
    renewBtn.addEventListener('click', async () => {
      if (!selected) return;
      try {
        const school = await api(`/vendor/schools/${selected}/renew`, {
          method: 'POST',
          body: JSON.stringify({ days: Number($('renewDays').value) }),
        });
        log(`${school.code} renewed to ${school.license_expires_at.slice(0, 10)}`);
        await loadSchools();
        openSchool(selected);
      } catch (error) {
        log(`renew failed: ${error.message}`);
      }
    });
  }

  const setPinBtn = $('setPin');
  if (setPinBtn) {
    setPinBtn.addEventListener('click', async () => {
      if (!selected) return;
      try {
        await api(`/vendor/schools/${selected}/admin-pin`, {
          method: 'POST',
          body: JSON.stringify({ pin: $('newAdminPin').value }),
        });
        $('newAdminPin').value = '';
        log(`admin PIN updated for ${selected}`);
      } catch (error) {
        log(`PIN change failed: ${error.message}`);
      }
    });
  }

  const teacherForm = $('teacherForm');
  if (teacherForm) {
    teacherForm.addEventListener('submit', async (event) => {
      event.preventDefault();
      if (!selected) return;
      try {
        const teacher = await api(`/vendor/schools/${selected}/teachers`, {
          method: 'POST',
          body: JSON.stringify({
            name: $('tName').value,
            username: $('tUser').value,
            pin: $('tPin').value,
            trcn: $('tTrcn').value,
          }),
        });
        log(`added ${teacher.name} (${teacher.username})`);
        teacherForm.reset();
        const teachers = await api(`/vendor/schools/${selected}/teachers`);
        renderTeachers(teachers);
        await loadSchools();
      } catch (error) {
        log(`add teacher failed: ${error.message}`);
      }
    });
  }

  const closeDetail = $('closeDetail');
  if (closeDetail) {
    closeDetail.addEventListener('click', () => {
      const detailEl = $('detail');
      if (detailEl) detailEl.hidden = true;
      selected = null;
      stopStaffPolling();
    });
  }
}

function initPage() {
  const path = window.location.pathname;
  if (path.endsWith('register.html') || path.includes('/register')) {
    initRegisterPage();
  } else if (path.endsWith('schools.html') || path.includes('/schools')) {
    initSchoolsPage();
    loadSchools();
  }
  // index.html (home) only needs shared init
}

document.addEventListener('DOMContentLoaded', () => {
  initShared();
  initPage();
});