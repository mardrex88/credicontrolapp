// CrediControl Web Admin Application Logic
// Integrated with Firebase Backend credicontrol-m2zpx & Android App 1:1041045698297:android:eedd43edf134a16cc71428

import {
  auth,
  db,
  signInWithEmailAndPassword,
  signOut,
  onAuthStateChanged,
  collection,
  doc,
  addDoc,
  updateDoc,
  deleteDoc,
  query,
  where,
  onSnapshot,
  serverTimestamp,
  Timestamp,
  runTransaction
} from "./firebase-config.js";

import {
  calculateLoanBalance,
  calculateSimulation,
  getCurrentPeriodEndDate,
  addMonths
} from "./loan-calculator.js";

// Global State
let currentUser = null;
let clientsList = [];
let loansList = [];
let paymentsList = [];
let portfolioChart = null;

// Formatters
const currencyFormatter = new Intl.NumberFormat('es-MX', {
  style: 'currency',
  currency: 'MXN',
  minimumFractionDigits: 2
});

const dateFormatter = (date) => {
  if (!date) return '-';
  const d = date.toDate ? date.toDate() : new Date(date);
  return d.toLocaleDateString('es-MX', { day: '2-digit', month: '2-digit', year: 'numeric' });
};

const dateTimeFormatter = (date) => {
  if (!date) return '-';
  const d = date.toDate ? date.toDate() : new Date(date);
  return d.toLocaleString('es-MX', {
    day: '2-digit', month: '2-digit', year: 'numeric',
    hour: '2-digit', minute: '2-digit'
  });
};

// ==================== INITIALIZATION & AUTH ====================
document.addEventListener('DOMContentLoaded', () => {
  lucide.createIcons();
  setupAuthListeners();
  setupNavigation();
  setupModals();
  setupLoanSimulator();
  setupPaymentInputCalculator();
});

function setupAuthListeners() {
  const authView = document.getElementById('auth-view');
  const appView = document.getElementById('app-view');
  const loginForm = document.getElementById('login-form');
  const loginError = document.getElementById('login-error');
  const userDisplayEmail = document.getElementById('user-display-email');
  const btnLogout = document.getElementById('btn-logout');
  const btnFillDemo = document.getElementById('btn-fill-demo');
  const togglePassword = document.getElementById('toggle-password');
  const loginPassword = document.getElementById('login-password');

  // Fill demo credentials
  btnFillDemo?.addEventListener('click', () => {
    document.getElementById('login-email').value = 'demo@credicontrol.com';
    document.getElementById('login-password').value = 'Password123!';
  });

  // Toggle password visibility
  togglePassword?.addEventListener('click', () => {
    const isPass = loginPassword.type === 'password';
    loginPassword.type = isPass ? 'text' : 'password';
    togglePassword.innerHTML = `<i data-lucide="${isPass ? 'eye-off' : 'eye'}" class="w-4 h-4"></i>`;
    lucide.createIcons();
  });

  // Submit Login
  loginForm?.addEventListener('submit', async (e) => {
    e.preventDefault();
    loginError.classList.add('hidden');
    const email = document.getElementById('login-email').value.trim();
    const password = document.getElementById('login-password').value;

    const submitBtn = document.getElementById('btn-login-submit');
    submitBtn.disabled = true;
    submitBtn.innerHTML = `<span>Iniciando sesión...</span>`;

    try {
      await signInWithEmailAndPassword(auth, email, password);
    } catch (err) {
      console.error("Login error:", err);
      let msg = "Error al iniciar sesión.";
      if (err.code === 'auth/user-not-found' || err.code === 'auth/wrong-password' || err.code === 'auth/invalid-credential') {
        msg = "Credenciales incorrectas. Verifica correo y contraseña.";
      } else if (err.code === 'auth/too-many-requests') {
        msg = "Demasiados intentos fallidos. Intenta más tarde.";
      }
      loginError.textContent = msg;
      loginError.classList.remove('hidden');
    } finally {
      submitBtn.disabled = false;
      submitBtn.innerHTML = `<span>Iniciar Sesión en el Panel</span> <i data-lucide="arrow-right" class="w-4 h-4"></i>`;
      lucide.createIcons();
    }
  });

  // Logout
  btnLogout?.addEventListener('click', async () => {
    const res = await Swal.fire({
      title: '¿Cerrar Sesión?',
      text: 'Saldrás del panel de administración web.',
      icon: 'question',
      showCancelButton: true,
      confirmButtonColor: '#0f766e',
      cancelButtonColor: '#94a3b8',
      confirmButtonText: 'Sí, salir',
      cancelButtonText: 'Cancelar'
    });
    if (res.isConfirmed) {
      await signOut(auth);
    }
  });

  // Observe Auth State
  onAuthStateChanged(auth, (user) => {
    currentUser = user;
    if (user) {
      authView.classList.add('hidden');
      appView.classList.remove('hidden');
      userDisplayEmail.textContent = user.email;
      initDataSubscriptions(user.uid);
    } else {
      appView.classList.add('hidden');
      authView.classList.remove('hidden');
    }
  });
}

// ==================== NAVIGATION ====================
function setupNavigation() {
  const navButtons = document.querySelectorAll('.nav-item');
  const pageTitle = document.getElementById('page-title');

  const titles = {
    dashboard: 'Panel General y Métricas',
    loans: 'Préstamos y Cartera',
    clients: 'Clientes (Prestatarios)',
    payments: 'Historial de Cobranzas y Abonos',
    config: 'Configuración Firebase & App Android'
  };

  navButtons.forEach(btn => {
    btn.addEventListener('click', () => {
      const targetNav = btn.getAttribute('data-nav');
      if (!targetNav) return;

      navButtons.forEach(b => {
        b.classList.remove('active', 'bg-brand-700', 'text-white');
        b.classList.add('text-slate-400');
      });
      btn.classList.add('active', 'bg-brand-700', 'text-white');
      btn.classList.remove('text-slate-400');

      document.querySelectorAll('.page-section').forEach(sec => sec.classList.add('hidden'));
      const activeSec = document.getElementById(`section-${targetNav}`);
      if (activeSec) activeSec.classList.remove('hidden');

      if (pageTitle) pageTitle.textContent = titles[targetNav] || 'CrediControl';
      lucide.createIcons();
    });
  });

  // Header quick buttons
  document.getElementById('btn-quick-new-loan')?.addEventListener('click', () => openNewLoanModal());
  document.getElementById('btn-open-new-loan-modal')?.addEventListener('click', () => openNewLoanModal());
  document.getElementById('btn-quick-new-client')?.addEventListener('click', () => openNewClientModal());
  document.getElementById('btn-open-new-client-modal')?.addEventListener('click', () => openNewClientModal());

  // Search and filter listeners
  document.getElementById('loans-search-input')?.addEventListener('input', renderLoansList);
  document.getElementById('loans-filter-status')?.addEventListener('change', renderLoansList);
  document.getElementById('clients-search-input')?.addEventListener('input', renderClientsList);
  document.getElementById('btn-export-payments-csv')?.addEventListener('click', exportPaymentsToCSV);
}

// ==================== REALTIME FIRESTORE SUBSCRIPTIONS ====================
function initDataSubscriptions(userId) {
  // 1. Clients Stream
  const clientsQ = query(collection(db, 'clients'), where('userId', '==', userId));
  onSnapshot(clientsQ, (snap) => {
    clientsList = snap.docs.map(d => ({ id: d.id, ...d.data() }));
    renderClientsList();
    populateClientSelect();
    updateDashboardMetrics();
  }, (err) => console.error("Clients snapshot error:", err));

  // 2. Loans Stream
  const loansQ = query(collection(db, 'loans'), where('userId', '==', userId));
  onSnapshot(loansQ, (snap) => {
    loansList = snap.docs.map(d => ({ id: d.id, ...d.data() }));
    renderLoansList();
    renderRecentLoansDashboard();
    updateDashboardMetrics();
  }, (err) => console.error("Loans snapshot error:", err));

  // 3. Payments Stream
  const paymentsQ = query(collection(db, 'payments'), where('userId', '==', userId));
  onSnapshot(paymentsQ, (snap) => {
    paymentsList = snap.docs.map(d => ({ id: d.id, ...d.data() }));
    paymentsList.sort((a, b) => {
      const ta = a.paymentDate?.toDate ? a.paymentDate.toDate().getTime() : 0;
      const tb = b.paymentDate?.toDate ? b.paymentDate.toDate().getTime() : 0;
      return tb - ta;
    });
    renderPaymentsList();
    updateDashboardMetrics();
  }, (err) => console.error("Payments snapshot error:", err));
}

// ==================== DASHBOARD METRICS & CHARTS ====================
function updateDashboardMetrics() {
  let totalLoaned = 0;
  let totalCollected = 0;
  let totalPendingNow = 0;
  let activeCount = 0;
  let paidCount = 0;

  const now = new Date();

  loansList.forEach(loan => {
    totalLoaned += Number(loan.amount || 0);
    totalCollected += Number(loan.totalPaid || 0);

    const balance = calculateLoanBalance(loan, now);
    totalPendingNow += balance.totalPending;

    if (loan.status === 'paid' || balance.principalRemaining <= 0.01) {
      paidCount++;
    } else {
      activeCount++;
    }
  });

  // Update DOM metrics
  document.getElementById('metric-total-loaned').textContent = currencyFormatter.format(totalLoaned);
  document.getElementById('metric-total-pending').textContent = currencyFormatter.format(totalPendingNow);
  document.getElementById('metric-total-collected').textContent = currencyFormatter.format(totalCollected);
  document.getElementById('metric-active-count').textContent = activeCount;
  document.getElementById('metric-paid-count').textContent = `${paidCount} créditos liquidados`;
  document.getElementById('metric-clients-count').textContent = clientsList.length;
  document.getElementById('metric-payments-count').textContent = paymentsList.length;

  updatePortfolioChart(activeCount, paidCount);
}

function updatePortfolioChart(active, paid) {
  const ctx = document.getElementById('portfolioChart');
  if (!ctx) return;

  if (portfolioChart) {
    portfolioChart.destroy();
  }

  portfolioChart = new Chart(ctx, {
    type: 'doughnut',
    data: {
      labels: ['Activos', 'Liquidados'],
      datasets: [{
        data: [active || (paid ? 0 : 1), paid],
        backgroundColor: ['#0f766e', '#10b981'],
        borderWidth: 0,
        hoverOffset: 4
      }]
    },
    options: {
      responsive: true,
      maintainAspectRatio: false,
      plugins: {
        legend: {
          position: 'bottom',
          labels: { font: { size: 11 }, usePointStyle: true, boxWidth: 6 }
        }
      },
      cutout: '70%'
    }
  });
}

function renderRecentLoansDashboard() {
  const tbody = document.getElementById('dashboard-recent-loans');
  if (!tbody) return;

  if (loansList.length === 0) {
    tbody.innerHTML = `<tr><td colspan="6" class="p-6 text-center text-slate-400">No hay créditos registrados aún.</td></tr>`;
    return;
  }

  const recent = [...loansList].slice(0, 5);
  const now = new Date();

  tbody.innerHTML = recent.map(loan => {
    const isPaid = loan.status === 'paid';
    const balance = calculateLoanBalance(loan, now);
    return `
      <tr class="hover:bg-slate-50 transition">
        <td class="py-3 px-4 font-semibold text-slate-900">${loan.clientName || 'Sin Nombre'}</td>
        <td class="py-3 px-4 font-medium text-slate-700">${currencyFormatter.format(loan.amount)}</td>
        <td class="py-3 px-4 text-slate-600">${loan.interestRate}% mes <span class="text-slate-400 block text-[10px]">Cuota: ${currencyFormatter.format(loan.monthlyPayment)}</span></td>
        <td class="py-3 px-4">
          <span class="font-bold text-brand-700 block">${currencyFormatter.format(balance.totalPending)}</span>
          <span class="text-[10px] text-slate-500">Cap: ${currencyFormatter.format(balance.principalRemaining)} + Int: ${currencyFormatter.format(balance.accruedInterest)}</span>
        </td>
        <td class="py-3 px-4">
          <span class="px-2 py-0.5 rounded-full text-[10px] font-bold ${isPaid ? 'bg-emerald-100 text-emerald-800' : 'bg-brand-100 text-brand-800'}">
            ${isPaid ? 'LIQUIDADO' : 'ACTIVO'}
          </span>
        </td>
        <td class="py-3 px-4 text-right">
          <button onclick="window.openPaymentModal('${loan.id}')" ${isPaid ? 'disabled' : ''}
            class="px-2.5 py-1 text-xs font-semibold rounded-lg ${isPaid ? 'text-slate-300 bg-slate-100 cursor-not-allowed' : 'text-white bg-emerald-600 hover:bg-emerald-700 shadow-sm'} transition">
            Abonar
          </button>
        </td>
      </tr>
    `;
  }).join('');
  lucide.createIcons();
}

// ==================== LOANS LIST & CARD RENDERING ====================
function renderLoansList() {
  const container = document.getElementById('loans-container');
  if (!container) return;

  const search = document.getElementById('loans-search-input')?.value.toLowerCase().trim() || '';
  const filter = document.getElementById('loans-filter-status')?.value || 'all';

  const now = new Date();

  const filtered = loansList.filter(l => {
    const matchSearch = (l.clientName || '').toLowerCase().includes(search) || (l.notes || '').toLowerCase().includes(search);
    const isPaid = l.status === 'paid' || (Number(l.principalRemaining ?? l.amount) <= 0.01);
    const matchStatus = filter === 'all' || (filter === 'active' && !isPaid) || (filter === 'paid' && isPaid);
    return matchSearch && matchStatus;
  });

  if (filtered.length === 0) {
    container.innerHTML = `
      <div class="col-span-full bg-white p-10 rounded-2xl border border-slate-200 text-center text-slate-400">
        <i data-lucide="receipt" class="w-10 h-10 mx-auto mb-2 text-slate-300"></i>
        <p class="font-medium text-sm text-slate-600">No se encontraron préstamos con esos criterios.</p>
      </div>
    `;
    lucide.createIcons();
    return;
  }

  container.innerHTML = filtered.map(loan => {
    const isPaid = loan.status === 'paid' || (Number(loan.principalRemaining ?? loan.amount) <= 0.01);
    const balance = calculateLoanBalance(loan, now);

    return `
      <div class="bg-white rounded-2xl border border-slate-200 shadow-sm hover:shadow-md transition p-5 flex flex-col justify-between">
        <div>
          <div class="flex items-start justify-between mb-3">
            <div>
              <h3 class="font-bold text-slate-900 text-sm">${loan.clientName}</h3>
              <span class="text-[11px] text-slate-400 flex items-center gap-1 mt-0.5">
                <i data-lucide="calendar" class="w-3 h-3"></i>
                Inicio: ${dateFormatter(loan.startDate)}
              </span>
            </div>
            <span class="px-2 py-0.5 rounded-full text-[10px] font-bold ${isPaid ? 'bg-emerald-100 text-emerald-800' : 'bg-brand-100 text-brand-800'}">
              ${isPaid ? 'LIQUIDADO' : 'ACTIVO'}
            </span>
          </div>

          <!-- Pending Balance Box with Monthly Rule -->
          <div class="bg-slate-50 border border-slate-200 rounded-xl p-3 my-3">
            <span class="text-[10px] uppercase font-bold text-slate-500 tracking-wider block">Saldo Pendiente a la Consulta:</span>
            <span class="text-xl font-extrabold ${isPaid ? 'text-emerald-600' : 'text-brand-800'} block mt-0.5">
              ${currencyFormatter.format(balance.totalPending)}
            </span>
            <div class="mt-2 pt-2 border-t border-slate-200 text-[11px] space-y-0.5">
              <div class="flex justify-between text-slate-600">
                <span>Capital Adeudado:</span>
                <span class="font-bold text-slate-900">${currencyFormatter.format(balance.principalRemaining)}</span>
              </div>
              <div class="flex justify-between text-slate-600">
                <span>Interés Mensual Vigente (${balance.monthsPending} ${balance.monthsPending === 1 ? 'mes' : 'meses'}):</span>
                <span class="font-bold text-amber-700">${currencyFormatter.format(balance.accruedInterest)}</span>
              </div>
              <div class="text-[10px] text-brand-800 font-medium pt-1">
                Válido hasta corte: ${dateFormatter(balance.currentPeriodEndDate)}
              </div>
            </div>
          </div>

          <!-- Loan Terms -->
          <div class="grid grid-cols-2 gap-2 text-[11px] text-slate-600 mb-3">
            <div>
              <span class="text-slate-400 block text-[10px]">Monto Prestado:</span>
              <span class="font-semibold text-slate-900">${currencyFormatter.format(loan.amount)}</span>
            </div>
            <div>
              <span class="text-slate-400 block text-[10px]">Tasa Mensual:</span>
              <span class="font-semibold text-slate-900">${loan.interestRate}% mes (${loan.termMonths} meses)</span>
            </div>
            <div>
              <span class="text-slate-400 block text-[10px]">Cuota Acordada:</span>
              <span class="font-semibold text-slate-900">${currencyFormatter.format(loan.monthlyPayment)}/mes</span>
            </div>
            <div>
              <span class="text-slate-400 block text-[10px]">Total Abonado:</span>
              <span class="font-semibold text-emerald-600">${currencyFormatter.format(loan.totalPaid)}</span>
            </div>
          </div>
        </div>

        <!-- Action Buttons -->
        <div class="pt-3 border-t border-slate-100 flex items-center justify-between gap-2">
          <button onclick="window.deleteLoan('${loan.id}')" class="p-2 text-slate-400 hover:text-red-600 hover:bg-red-50 rounded-lg transition" title="Eliminar crédito">
            <i data-lucide="trash-2" class="w-4 h-4"></i>
          </button>
          <button onclick="window.openPaymentModal('${loan.id}')" ${isPaid ? 'disabled' : ''}
            class="flex-1 py-1.5 px-3 bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-semibold rounded-lg flex items-center justify-center gap-1.5 shadow-sm transition ${isPaid ? 'opacity-40 cursor-not-allowed' : ''}">
            <i data-lucide="receipt" class="w-3.5 h-3.5"></i>
            <span>${isPaid ? 'Liquidado' : 'Registrar Abono'}</span>
          </button>
        </div>
      </div>
    `;
  }).join('');
  lucide.createIcons();
}

// ==================== CLIENTS LIST ====================
function renderClientsList() {
  const tbody = document.getElementById('clients-table-body');
  if (!tbody) return;

  const search = document.getElementById('clients-search-input')?.value.toLowerCase().trim() || '';
  const filtered = clientsList.filter(c => {
    return (c.name || '').toLowerCase().includes(search) ||
      (c.identification || '').toLowerCase().includes(search) ||
      (c.phone || '').toLowerCase().includes(search);
  });

  if (filtered.length === 0) {
    tbody.innerHTML = `<tr><td colspan="5" class="p-6 text-center text-slate-400">No se encontraron clientes.</td></tr>`;
    return;
  }

  tbody.innerHTML = filtered.map(c => `
    <tr class="hover:bg-slate-50 transition">
      <td class="py-3 px-4 font-bold text-slate-900">${c.name}</td>
      <td class="py-3 px-4 text-slate-700 font-mono">${c.identification || '-'}</td>
      <td class="py-3 px-4 text-slate-700">${c.phone || '-'}</td>
      <td class="py-3 px-4 text-slate-500">${c.email ? `${c.email}<br>` : ''}${c.address || ''}</td>
      <td class="py-3 px-4 text-right space-x-1">
        <button onclick="window.editClient('${c.id}')" class="p-1.5 text-slate-400 hover:text-brand-700 hover:bg-slate-100 rounded-lg transition" title="Editar">
          <i data-lucide="edit-2" class="w-4 h-4"></i>
        </button>
        <button onclick="window.deleteClient('${c.id}', '${c.name}')" class="p-1.5 text-slate-400 hover:text-red-600 hover:bg-red-50 rounded-lg transition" title="Eliminar">
          <i data-lucide="trash-2" class="w-4 h-4"></i>
        </button>
      </td>
    </tr>
  `).join('');
  lucide.createIcons();
}

function populateClientSelect() {
  const select = document.getElementById('loan-client-select');
  if (!select) return;
  select.innerHTML = '<option value="">Seleccione un cliente registrado...</option>' +
    clientsList.map(c => `<option value="${c.id}">${c.name} (${c.identification || c.phone})</option>`).join('');
}

// ==================== PAYMENTS LIST ====================
function renderPaymentsList() {
  const tbody = document.getElementById('payments-table-body');
  if (!tbody) return;

  if (paymentsList.length === 0) {
    tbody.innerHTML = `<tr><td colspan="6" class="p-6 text-center text-slate-400">Aún no hay abonos registrados.</td></tr>`;
    return;
  }

  tbody.innerHTML = paymentsList.map(p => `
    <tr class="hover:bg-slate-50 transition">
      <td class="py-3 px-4 text-slate-600">${dateTimeFormatter(p.paymentDate)}</td>
      <td class="py-3 px-4 font-bold text-slate-900">${p.clientName}</td>
      <td class="py-3 px-4 font-extrabold text-emerald-600 text-sm">${currencyFormatter.format(p.amountPaid)}</td>
      <td class="py-3 px-4 text-slate-700">
        <span class="text-amber-700 font-medium">Int: ${currencyFormatter.format(p.interestPaid || 0)}</span> /
        <span class="text-blue-700 font-medium">Cap: ${currencyFormatter.format(p.principalPaid || 0)}</span>
      </td>
      <td class="py-3 px-4 font-bold text-slate-800">${currencyFormatter.format(p.principalRemainingAfter || 0)}</td>
      <td class="py-3 px-4 text-slate-500">${p.paymentMethod || 'Efectivo'}${p.notes ? ` (${p.notes})` : ''}</td>
    </tr>
  `).join('');
  lucide.createIcons();
}

function exportPaymentsToCSV() {
  if (paymentsList.length === 0) {
    Swal.fire('Sin datos', 'No hay pagos registrados para exportar.', 'info');
    return;
  }

  const headers = ['Fecha', 'Cliente', 'Monto Pagado', 'Interés Cubierto', 'Amortización Capital', 'Capital Restante', 'Método', 'Notas'];
  const rows = paymentsList.map(p => [
    dateTimeFormatter(p.paymentDate),
    `"${p.clientName}"`,
    p.amountPaid,
    p.interestPaid || 0,
    p.principalPaid || 0,
    p.principalRemainingAfter || 0,
    `"${p.paymentMethod || ''}"`,
    `"${p.notes || ''}"`
  ]);

  const csvContent = 'data:text/csv;charset=utf-8,' + [headers.join(','), ...rows.map(e => e.join(','))].join('\n');
  const encodedUri = encodeURI(csvContent);
  const link = document.createElement('a');
  link.setAttribute('href', encodedUri);
  link.setAttribute('download', `credicontrol_cobranzas_${new Date().toISOString().slice(0, 10)}.csv`);
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
}

// ==================== MODALS & FORMS ====================
function setupModals() {
  document.querySelectorAll('.modal-close').forEach(btn => {
    btn.addEventListener('click', () => {
      document.querySelectorAll('#modal-client, #modal-loan, #modal-payment').forEach(m => m.classList.add('hidden'));
    });
  });

  // Client form submit
  document.getElementById('form-client')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const id = document.getElementById('client-id').value;
    const name = document.getElementById('client-name').value.trim();
    const identification = document.getElementById('client-identification').value.trim();
    const phone = document.getElementById('client-phone').value.trim();
    const email = document.getElementById('client-email').value.trim();
    const address = document.getElementById('client-address').value.trim();

    try {
      if (id) {
        await updateDoc(doc(db, 'clients', id), { name, identification, phone, email, address });
        Swal.fire('Actualizado', 'Cliente modificado con éxito.', 'success');
      } else {
        await addDoc(collection(db, 'clients'), {
          userId: currentUser.uid,
          name, identification, phone, email, address,
          createdAt: serverTimestamp()
        });
        Swal.fire('Registrado', 'Cliente agregado a la cartera.', 'success');
      }
      document.getElementById('modal-client').classList.add('hidden');
    } catch (err) {
      console.error("Error saving client:", err);
      Swal.fire('Error', 'No se pudo guardar el cliente: ' + err.message, 'error');
    }
  });

  // Loan form submit
  document.getElementById('form-loan')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const clientId = document.getElementById('loan-client-select').value;
    const client = clientsList.find(c => c.id === clientId);
    if (!client) {
      Swal.fire('Error', 'Selecciona un cliente válido.', 'warning');
      return;
    }

    const amount = Number(document.getElementById('loan-amount').value);
    const interestRate = Number(document.getElementById('loan-rate').value);
    const termMonths = Number(document.getElementById('loan-term').value);
    const startDateStr = document.getElementById('loan-start-date').value;
    const paymentDay = Number(document.getElementById('loan-payment-day').value);
    const notes = document.getElementById('loan-notes').value.trim();

    const sim = calculateSimulation({ amount, interestRate, termMonths, startDate: startDateStr });

    // Regla: Desde el inicio ya debe 1 mes de interés
    const firstMonthInterest = amount * (interestRate / 100);
    const initialRemainingBalance = amount + firstMonthInterest;

    try {
      await addDoc(collection(db, 'loans'), {
        userId: currentUser.uid,
        clientId: client.id,
        clientName: client.name,
        amount,
        interestRate,
        termMonths,
        monthlyPayment: sim.monthlyPayment,
        totalPayable: sim.totalPayable,
        totalPaid: 0,
        remainingBalance: initialRemainingBalance,
        principalRemaining: amount,
        interestPaidTotal: 0,
        monthsInterestPaid: 0,
        partialInterestPaid: 0,
        unpaidInterest: firstMonthInterest,
        lastInterestDate: Timestamp.fromDate(new Date(startDateStr)),
        status: 'active',
        startDate: Timestamp.fromDate(new Date(startDateStr)),
        paymentDay,
        notes,
        createdAt: serverTimestamp()
      });

      Swal.fire('Préstamo Creado', 'El crédito se encuentra activo y visible en la app Android.', 'success');
      document.getElementById('modal-loan').classList.add('hidden');
    } catch (err) {
      console.error("Error creating loan:", err);
      Swal.fire('Error', 'No se pudo registrar el crédito: ' + err.message, 'error');
    }
  });

  // Payment form submit with Firestore Transaction
  document.getElementById('form-payment')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const loanId = document.getElementById('payment-loan-id').value;
    const clientId = document.getElementById('payment-client-id').value;
    const clientName = document.getElementById('payment-client-name').value;
    const amountPaid = Number(document.getElementById('payment-amount').value);
    const paymentMethod = document.getElementById('payment-method').value;
    const notes = document.getElementById('payment-notes').value.trim();

    if (amountPaid <= 0) {
      Swal.fire('Monto inválido', 'El abono debe ser mayor a cero.', 'warning');
      return;
    }

    const loanDocRef = doc(db, 'loans', loanId);

    try {
      await runTransaction(db, async (transaction) => {
        const loanSnap = await transaction.get(loanDocRef);
        if (!loanSnap.exists()) throw new Error('El préstamo no existe.');

        const loan = { id: loanSnap.id, ...loanSnap.data() };
        const now = new Date();
        const balance = calculateLoanBalance(loan, now);
        const interestDue = balance.accruedInterest;

        // Distribución del pago:
        // 1. Cubre primero el interés mensual generado
        // 2. El excedente amortiza directamente el capital
        const interestPaid = amountPaid >= interestDue ? interestDue : amountPaid;
        const principalPaid = amountPaid > interestDue ? (amountPaid - interestDue) : 0;
        const newPrincipalRemaining = Math.max(0, loan.principalRemaining - principalPaid);
        const newInterestPaidTotal = (loan.interestPaidTotal || 0) + interestPaid;
        const newTotalPaid = (loan.totalPaid || 0) + amountPaid;

        // Calcular nuevos meses cubiertos
        const monthlyInterest = loan.principalRemaining * (loan.interestRate / 100);
        let newMonthsInterestPaid = loan.monthsInterestPaid || 0;
        let newPartialInterestPaid = (loan.partialInterestPaid || 0) + interestPaid;

        if (monthlyInterest > 0) {
          const additionalFullMonths = Math.floor(newPartialInterestPaid / monthlyInterest);
          newMonthsInterestPaid += additionalFullMonths;
          newPartialInterestPaid -= (additionalFullMonths * monthlyInterest);
        }

        const remainingInterest = Math.max(0, interestDue - interestPaid);
        const newTotalRemaining = newPrincipalRemaining + remainingInterest;
        const newStatus = newPrincipalRemaining <= 0.01 ? 'paid' : 'active';

        // 1. Crear documento de pago
        const newPaymentRef = doc(collection(db, 'payments'));
        transaction.set(newPaymentRef, {
          userId: currentUser.uid,
          loanId,
          clientId,
          clientName,
          amountPaid,
          interestPaid,
          principalPaid,
          principalRemainingAfter: newPrincipalRemaining,
          installmentNumber: 1,
          paymentDate: Timestamp.fromDate(now),
          paymentMethod,
          remainingBalanceAfter: newTotalRemaining,
          notes,
          createdAt: serverTimestamp()
        });

        // 2. Actualizar documento del préstamo
        transaction.update(loanDocRef, {
          principalRemaining: newPrincipalRemaining,
          interestPaidTotal: newInterestPaidTotal,
          monthsInterestPaid: newMonthsInterestPaid,
          partialInterestPaid: newPartialInterestPaid,
          unpaidInterest: remainingInterest,
          totalPaid: newTotalPaid,
          remainingBalance: newTotalRemaining,
          status: newStatus,
          updatedAt: serverTimestamp()
        });
      });

      Swal.fire({
        title: '¡Abono Confirmado!',
        text: 'El pago se procesó y actualizó el saldo del cliente en la app Android y en este portal.',
        icon: 'success',
        confirmButtonColor: '#0f766e'
      });
      document.getElementById('modal-payment').classList.add('hidden');
    } catch (err) {
      console.error("Payment transaction error:", err);
      Swal.fire('Error', 'No se pudo registrar el pago: ' + err.message, 'error');
    }
  });
}

// ==================== LOAN SIMULATOR ====================
function setupLoanSimulator() {
  const amountInput = document.getElementById('loan-amount');
  const rateInput = document.getElementById('loan-rate');
  const termInput = document.getElementById('loan-term');
  const startDateInput = document.getElementById('loan-start-date');

  // Set default start date to today
  if (startDateInput) {
    startDateInput.value = new Date().toISOString().slice(0, 10);
  }

  function updateSim() {
    const amount = Number(amountInput?.value || 0);
    const rate = Number(rateInput?.value || 0);
    const term = Number(termInput?.value || 1);
    const start = startDateInput?.value || new Date().toISOString().slice(0, 10);

    const sim = calculateSimulation({ amount, interestRate: rate, termMonths: term, startDate: start });
    const firstMonthInterest = amount * (rate / 100);
    const initialTotal = amount + firstMonthInterest;

    document.getElementById('sim-monthly-payment').textContent = `${currencyFormatter.format(sim.monthlyPayment)} / mes`;
    document.getElementById('sim-month1-interest').textContent = currencyFormatter.format(firstMonthInterest);
    document.getElementById('sim-month1-total').textContent = currencyFormatter.format(initialTotal);
  }

  amountInput?.addEventListener('input', updateSim);
  rateInput?.addEventListener('input', updateSim);
  termInput?.addEventListener('input', updateSim);
  startDateInput?.addEventListener('input', updateSim);
  updateSim();
}

// ==================== PAYMENT MODAL BREAKDOWN ====================
let currentSelectedLoanForPayment = null;

function setupPaymentInputCalculator() {
  const payInput = document.getElementById('payment-amount');
  const box = document.getElementById('payment-breakdown-box');

  payInput?.addEventListener('input', () => {
    if (!currentSelectedLoanForPayment) return;
    const amount = Number(payInput.value || 0);
    if (amount <= 0) {
      box?.classList.add('hidden');
      return;
    }

    box?.classList.remove('hidden');
    const balance = calculateLoanBalance(currentSelectedLoanForPayment, new Date());
    const interestDue = balance.accruedInterest;

    const interestPortion = amount >= interestDue ? interestDue : amount;
    const principalPortion = amount > interestDue ? (amount - interestDue) : 0;
    const newPrincipal = Math.max(0, balance.principalRemaining - principalPortion);

    document.getElementById('breakdown-interest').textContent = currencyFormatter.format(interestPortion);
    document.getElementById('breakdown-principal').textContent = currencyFormatter.format(principalPortion);
    document.getElementById('breakdown-new-principal').textContent = currencyFormatter.format(newPrincipal);
  });
}

// ==================== GLOBAL WINDOW ACTIONS ====================
window.openNewLoanModal = function() {
  populateClientSelect();
  document.getElementById('form-loan')?.reset();
  document.getElementById('loan-amount').value = '10000';
  document.getElementById('loan-rate').value = '10';
  document.getElementById('loan-term').value = '6';
  document.getElementById('loan-start-date').value = new Date().toISOString().slice(0, 10);
  document.getElementById('loan-payment-day').value = '15';
  document.getElementById('modal-loan')?.classList.remove('hidden');
};

window.openNewClientModal = function() {
  document.getElementById('form-client')?.reset();
  document.getElementById('client-id').value = '';
  document.getElementById('modal-client-title').textContent = 'Registrar Nuevo Cliente';
  document.getElementById('modal-client')?.classList.remove('hidden');
};

window.editClient = function(id) {
  const c = clientsList.find(x => x.id === id);
  if (!c) return;
  document.getElementById('client-id').value = c.id;
  document.getElementById('client-name').value = c.name || '';
  document.getElementById('client-identification').value = c.identification || '';
  document.getElementById('client-phone').value = c.phone || '';
  document.getElementById('client-email').value = c.email || '';
  document.getElementById('client-address').value = c.address || '';
  document.getElementById('modal-client-title').textContent = 'Editar Cliente';
  document.getElementById('modal-client')?.classList.remove('hidden');
};

window.deleteClient = async function(id, name) {
  const res = await Swal.fire({
    title: `¿Eliminar a ${name}?`,
    text: 'Esta acción no se puede deshacer.',
    icon: 'warning',
    showCancelButton: true,
    confirmButtonColor: '#ef4444',
    confirmButtonText: 'Sí, eliminar',
    cancelButtonText: 'Cancelar'
  });
  if (res.isConfirmed) {
    try {
      await deleteDoc(doc(db, 'clients', id));
      Swal.fire('Eliminado', 'Cliente removido.', 'success');
    } catch (err) {
      Swal.fire('Error', err.message, 'error');
    }
  }
};

window.deleteLoan = async function(id) {
  const res = await Swal.fire({
    title: '¿Eliminar Crédito?',
    text: 'Se eliminará el registro de este préstamo.',
    icon: 'warning',
    showCancelButton: true,
    confirmButtonColor: '#ef4444',
    confirmButtonText: 'Sí, eliminar',
    cancelButtonText: 'Cancelar'
  });
  if (res.isConfirmed) {
    try {
      await deleteDoc(doc(db, 'loans', id));
      Swal.fire('Eliminado', 'Préstamo removido.', 'success');
    } catch (err) {
      Swal.fire('Error', err.message, 'error');
    }
  }
};

window.openPaymentModal = function(loanId) {
  const loan = loansList.find(l => l.id === loanId);
  if (!loan) return;
  currentSelectedLoanForPayment = loan;

  const now = new Date();
  const balance = calculateLoanBalance(loan, now);

  document.getElementById('payment-loan-id').value = loan.id;
  document.getElementById('payment-client-id').value = loan.clientId;
  document.getElementById('payment-client-name').value = loan.clientName;

  document.getElementById('payment-modal-client-name').textContent = loan.clientName;
  document.getElementById('payment-modal-principal').textContent = currencyFormatter.format(balance.principalRemaining);
  document.getElementById('payment-modal-interest-label').textContent = `Interés mensual (${balance.monthsPending} ${balance.monthsPending === 1 ? 'mes' : 'meses'}):`;
  document.getElementById('payment-modal-interest').textContent = currencyFormatter.format(balance.accruedInterest);
  document.getElementById('payment-modal-total-pending').textContent = currencyFormatter.format(balance.totalPending);

  // Suggested default: monthly payment or total pending
  const suggested = balance.totalPending < loan.monthlyPayment && balance.totalPending > 0
    ? balance.totalPending
    : loan.monthlyPayment;
  document.getElementById('payment-amount').value = suggested.toFixed(2);
  document.getElementById('payment-breakdown-box')?.classList.remove('hidden');

  // Trigger breakdown preview
  const payEvent = new Event('input');
  document.getElementById('payment-amount')?.dispatchEvent(payEvent);

  document.getElementById('modal-payment')?.classList.remove('hidden');
};
