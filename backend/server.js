require('dotenv').config();
const express = require('express');
const axios = require('axios');
const cors = require('cors');
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

const app = express();
app.use(cors());

// Raw body for webhook signature verification (must be BEFORE express.json)
app.use('/fedapay-webhook', express.raw({ type: '*/*', limit: '10kb' }));

app.use(express.json({ limit: '10kb' }));

const PORT = process.env.PORT || 3000;
const FEDAPAY_SECRET_KEY = process.env.FEDAPAY_SECRET_KEY;
const FEDAPAY_ENV = process.env.FEDAPAY_ENVIRONMENT || 'live';
const FEDAPAY_WEBHOOK_SECRET = process.env.FEDAPAY_WEBHOOK_SECRET;
const FEDAPAY_BASE = FEDAPAY_ENV === 'sandbox'
  ? 'https://sandbox-api.fedapay.com/v1'
  : 'https://api.fedapay.com/v1';
const CALLBACK_URL = process.env.CALLBACK_URL || 'https://gest-boutique.com/pay/payment-redirect';
const FEDAPAY_WEBHOOK_URL = process.env.FEDAPAY_WEBHOOK_URL || 'https://gest-boutique.com/pay/fedapay-webhook';
const DATA_DIR = process.env.DATA_DIR || __dirname;
const ACTIVATION_CODES_FILE = process.env.ACTIVATION_CODES_FILE || path.join(DATA_DIR, 'activation_codes.json');
const WEBHOOK_APPROVALS_FILE = path.join(DATA_DIR, 'webhook_approvals.json');
const PAYMENT_RETURN_URLS_FILE = path.join(DATA_DIR, 'payment_return_urls.json');
const ADMIN_SECRET = process.env.ADMIN_SECRET || 'gb-admin-2026';

const FEDAPAY_HEADERS = {
  'Authorization': `Bearer ${FEDAPAY_SECRET_KEY}`,
  'Content-Type': 'application/json',
  'Accept': 'application/json',
};

// ---------- Helpers ----------

function verifyWebhookSignature(payload, signature) {
  if (!FEDAPAY_WEBHOOK_SECRET || !signature) return false;
  const expected = crypto
    .createHmac('sha256', FEDAPAY_WEBHOOK_SECRET)
    .update(payload)
    .digest('hex');
  return crypto.timingSafeEqual(Buffer.from(expected), Buffer.from(signature));
}

function parsePhone(phone) {
  const digits = phone.replace(/[^0-9]/g, '');
  const codes = {
    '229': 'BJ', '237': 'CM', '225': 'CI', '221': 'SN',
    '223': 'ML', '226': 'BF', '228': 'TG', '227': 'NE',
    '224': 'GN', '233': 'GH', '234': 'NG',
  };
  for (const [code, country] of Object.entries(codes)) {
    if (digits.startsWith(code)) {
      return { country, number: digits };
    }
  }
  return { country: 'BJ', number: digits };
}

function splitName(fullName) {
  const parts = fullName.trim().split(/\s+/);
  return {
    firstname: parts.slice(0, -1).join(' ') || parts[0],
    lastname: parts.length > 1 ? parts[parts.length - 1] : parts[0],
  };
}

// ---------- FedaPay API calls ----------

async function createFedaPayTransaction({ description, amount, customer, redirect_url }) {
  const payload = {
    description,
    amount,
    currency: { iso: 'XOF' },
    callback_url: FEDAPAY_WEBHOOK_URL,
    customer,
  };
  // Toujours rediriger vers la page HTTP de confirmation (/payment-redirect),
  // jamais vers un schéma custom (ex: gestbouti://) que FedaPay ne sait pas
  // gérer ni vers l'origine web du client. C'est la page /payment-redirect
  // qui relance ensuite le deep link vers l'application.
  payload.redirect_url = CALLBACK_URL;
  const res = await axios.post(`${FEDAPAY_BASE}/transactions`, payload, { headers: FEDAPAY_HEADERS });
  return res.data;
}

async function getFedaPayTransaction(transactionId) {
  const res = await axios.get(`${FEDAPAY_BASE}/transactions/${transactionId}`, { headers: FEDAPAY_HEADERS });
  return res.data;
}

// ---------- Activation Codes ----------

function loadActivationCodes() {
  try {
    if (fs.existsSync(ACTIVATION_CODES_FILE)) {
      const data = fs.readFileSync(ACTIVATION_CODES_FILE, 'utf8');
      return JSON.parse(data);
    }
  } catch (e) {
    console.error('Erreur lecture codes:', e.message);
  }
  return [];
}

function saveActivationCodes(codes) {
  try {
    fs.writeFileSync(ACTIVATION_CODES_FILE, JSON.stringify(codes, null, 2), 'utf8');
  } catch (e) {
    console.error('Erreur écriture codes:', e.message);
  }
}

function generateCode() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  const segments = [];
  for (let s = 0; s < 3; s++) {
    let seg = '';
    for (let i = 0; i < 4; i++) {
      seg += chars.charAt(Math.floor(Math.random() * chars.length));
    }
    segments.push(seg);
  }
  return `GB-${segments.join('-')}`;
}

// Générer un code d'activation
app.post('/activation-codes/generate', (req, res) => {
  const { admin_secret, plan_type, duration_months, quantity } = req.body;

  if (admin_secret !== ADMIN_SECRET) {
    return res.status(403).json({ success: false, message: 'Non autorisé' });
  }

  const months = duration_months || 6;
  const plan = plan_type || 'soloProMulti';
  const qty = Math.min(quantity || 1, 50);
  const codes = loadActivationCodes();
  const generated = [];

  for (let i = 0; i < qty; i++) {
    let code;
    do {
      code = generateCode();
    } while (codes.some(c => c.code === code));

    const entry = {
      code,
      plan_type: plan,
      duration_months: months,
      is_used: false,
      created_at: new Date().toISOString(),
      redeemed_at: null,
      redeemed_by: null,
    };
    codes.push(entry);
    generated.push(entry);
  }

  saveActivationCodes(codes);
  console.log(`${qty} code(s) d'activation généré(s) pour ${plan} (${months} mois)`);

  return res.json({
    success: true,
    codes: generated.map(c => ({
      code: c.code,
      plan_type: c.plan_type,
      duration_months: c.duration_months,
    })),
  });
});

// Valider et activer un code
app.post('/activation-codes/validate', (req, res) => {
  const { code, store_id } = req.body;

  if (!code || !store_id) {
    return res.status(400).json({ success: false, message: 'Code et store_id requis' });
  }

  const cleanCode = code.trim().toUpperCase();
  const codes = loadActivationCodes();
  const entry = codes.find(c => c.code === cleanCode);

  if (!entry) {
    return res.status(404).json({ success: false, message: 'Code d\'activation invalide' });
  }

  if (entry.is_used) {
    return res.status(400).json({
      success: false,
      message: `Code déjà utilisé le ${entry.redeemed_at} par ${entry.redeemed_by}`,
    });
  }

  entry.is_used = true;
  entry.redeemed_at = new Date().toISOString();
  entry.redeemed_by = store_id;
  saveActivationCodes(codes);

  console.log(`Code激活é: ${cleanCode} → ${store_id} (${entry.plan_type}, ${entry.duration_months} mois)`);

  return res.json({
    success: true,
    plan_type: entry.plan_type,
    duration_months: entry.duration_months,
    message: `${entry.duration_months} mois d'abonnement ${entry.plan_type} activés`,
  });
});

// Lister les codes (admin)
app.get('/activation-codes', (req, res) => {
  const adminSecret = req.headers['x-admin-secret'];
  if (adminSecret !== ADMIN_SECRET) {
    return res.status(403).json({ success: false, message: 'Non autorisé' });
  }

  const codes = loadActivationCodes();
  return res.json({
    success: true,
    total: codes.length,
    available: codes.filter(c => !c.is_used).length,
    used: codes.filter(c => c.is_used).length,
    codes: codes,
  });
});

// Supprimer un code (admin)
app.delete('/activation-codes/:code', (req, res) => {
  const adminSecret = req.headers['x-admin-secret'];
  if (adminSecret !== ADMIN_SECRET) {
    return res.status(403).json({ success: false, message: 'Non autorisé' });
  }

  const code = req.params.code.toUpperCase();
  const codes = loadActivationCodes();
  const idx = codes.findIndex(c => c.code === code);

  if (idx === -1) {
    return res.status(404).json({ success: false, message: 'Code introuvable' });
  }

  codes.splice(idx, 1);
  saveActivationCodes(codes);
  return res.json({ success: true, message: 'Code supprimé' });
});

// ---------- Routes existantes ----------

app.get('/', (_req, res) => res.json({ status: 'ok', service: 'Gest-Boutique FedaPay' }));
app.get('/health', (_req, res) => res.json({ status: 'ok' }));

// Créer un paiement FedaPay
app.post('/create-payment', async (req, res) => {
  try {
    const { amount, description, customer_name, customer_phone, customer_email, redirect_url } = req.body;

    if (!amount || !description || !customer_name) {
      return res.status(400).json({ success: false, message: 'Champs requis manquants' });
    }

    const nameParts = splitName(customer_name);

    const customer = {
      firstname: nameParts.firstname,
      lastname: nameParts.lastname,
    };
    if (customer_phone) {
      const phoneInfo = parsePhone(customer_phone);
      customer.phone_number = { number: phoneInfo.number, country: phoneInfo.country };
    }
    if (customer_email) {
      customer.email = customer_email;
    }

    const result = await createFedaPayTransaction({
      description,
      amount: Math.round(amount),
      customer,
      redirect_url,
    });

    console.log('FedaPay response:', JSON.stringify(result, null, 2));

    const txnWrapper = result?.['v1/transaction'];
    const transaction = txnWrapper || result?.v1?.transaction;
    if (!transaction) {
      const errMsg = result?.['v1/message']
        || result?.v1?.message
        || result?.message
        || JSON.stringify(result?.errors || result)
        || 'Réponse FedaPay invalide';
      return res.status(500).json({ success: false, message: errMsg });
    }

    const paymentUrl = transaction.payment_url?.url
      || transaction.payment_url
      || null;

    // Si le client est une application web, on mémorise son origine pour
    // pouvoir le renvoyer vers elle depuis /payment-redirect.
    if (transaction?.id && redirect_url && /^https?:\/\//i.test(redirect_url)) {
      paymentReturnUrls[String(transaction.id)] = redirect_url;
      savePaymentReturnUrls();
      console.log(`Retour web mémorisé pour la transaction ${transaction.id} → ${redirect_url}`);
    }

    return res.json({
      success: true,
      transaction_id: transaction.id,
      reference: transaction.reference,
      payment_url: paymentUrl,
    });
  } catch (err) {
    console.error('Erreur /create-payment:', err?.response?.data || err.message);
    const msg = err?.response?.data?.v1?.transaction?.message
      || err?.response?.data?.message
      || 'Erreur lors de la création du paiement';
    return res.status(500).json({ success: false, message: msg });
  }
});

// Vérifier le statut d'un paiement
app.get('/verify-payment/:id', async (req, res) => {
  try {
    const result = await getFedaPayTransaction(req.params.id);
    const transaction = result?.['v1/transaction'] || result?.v1?.transaction || result?.transaction;

    if (!transaction) {
      return res.status(404).json({ success: false, message: 'Transaction introuvable' });
    }

    return res.json({
      success: true,
      status: transaction.status,
      transaction: {
        id: transaction.id,
        status: transaction.status,
        reference: transaction.reference,
        amount: transaction.amount,
      },
    });
  } catch (err) {
    console.error('Erreur /verify-payment:', err?.response?.data || err.message);
    return res.status(500).json({ success: false, message: 'Erreur de vérification' });
  }
});

// Redirection après paiement FedaPay (callback)
app.get('/payment-redirect', (req, res) => {
  const { status, id } = req.query;
  const result = status === 'approved' ? 'réussi' : status === 'declined' ? 'refusé' : 'annulé';
  const icon = status === 'approved' ? '✅' : '❌';

  // Retour vers une application web (origine mémorisée à la création du paiement)
  const storedReturn = paymentReturnUrls[String(id)];
  let returnUrl = (typeof storedReturn === 'string' && /^https?:\/\//i.test(storedReturn)) ? storedReturn : '';
  returnUrl = returnUrl.replace(/["'<>\r\n]/g, '');

  if (returnUrl) {
    console.log(`payment-redirect: retour web ${returnUrl} (status=${status}, id=${id})`);
    return res.send(`<!DOCTYPE html>
<html lang="fr"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Paiement ${result}</title>
<style>body{font-family:sans-serif;display:flex;justify-content:center;align-items:center;min-height:100vh;margin:0;background:#f5f5f5;text-align:center}
.card{background:#fff;padding:40px;border-radius:16px;box-shadow:0 4px 20px rgba(0,0,0,.1);max-width:400px}
.icon{font-size:64px;margin-bottom:16px}
h1{margin:0 0 8px;font-size:22px;color:#1a1a2e}
p{margin:0 0 24px;color:#6b7280;font-size:14px}
.btn{display:inline-block;padding:12px 28px;background:#0F9D8A;color:#fff;border:none;border-radius:8px;font-size:15px;font-weight:600;text-decoration:none;cursor:pointer}
.btn:hover{background:#00796B}</style>
</head><body>
<div class="card"><div class="icon">${icon}</div>
<h1>Paiement ${result}</h1>
<p>Transaction #${id || 'N/A'}<br>Retour à l'application web...</p>
<a class="btn" href="${returnUrl}">Revenir à l'application</a>
</div>
<script>
  window.location.replace('${returnUrl}');
</script>
</body></html>`);
  }

  // Cas mobile : deep link vers l'application via le schéma custom gestbouti://
  const query = `status=${status || ''}&id=${id || ''}`;
  const deepLink = `gestbouti://payment-callback?${query}`;
  // Lien Android Intent pour que Chrome mobile ouvre directement l'app
  const intentLink = `intent://payment-callback?${query}#Intent;scheme=gestbouti;package=com.example.gestbouti;S.browser_fallback_url=${encodeURIComponent(deepLink)};end`;
  res.send(`<!DOCTYPE html>
<html lang="fr"><head><meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Paiement ${result}</title>
<style>body{font-family:sans-serif;display:flex;justify-content:center;align-items:center;min-height:100vh;margin:0;background:#f5f5f5;text-align:center}
.card{background:#fff;padding:40px;border-radius:16px;box-shadow:0 4px 20px rgba(0,0,0,.1);max-width:400px}
.icon{font-size:64px;margin-bottom:16px}
h1{margin:0 0 8px;font-size:22px;color:#1a1a2e}
p{margin:0 0 24px;color:#6b7280;font-size:14px}
.btn{display:inline-block;padding:12px 28px;background:#0F9D8A;color:#fff;border:none;border-radius:8px;font-size:15px;font-weight:600;text-decoration:none;cursor:pointer}
.btn:hover{background:#00796B}</style>
</head><body>
<div class="card"><div class="icon">${icon}</div>
<h1>Paiement ${result}</h1>
<p>Transaction #${id || 'N/A'}<br>Redirection vers l'application...</p>
<a class="btn" href="${intentLink}">Retour à l'application</a>
</div>
<script>
(function(){
  var target = '${deepLink}';
  // tente la redirection directe vers le deep link, sinon affiche le bouton
  window.location.href = target;
  setTimeout(function(){
    if (!document.hidden) {
      // Si on est resté sur la page (deep link non ouvert), on propose le bouton intent
      document.body.insertAdjacentHTML('afterbegin',
        '<div style="font-size:13px;color:#6b7280;margin-bottom:8px">Touchez "Retour à l\'application" si la redirection ne se fait pas</div>');
    }
  }, 2000);
})();
</script>
</body></html>`);
});

// Webhook FedaPay
function loadPaymentReturnUrls() {
  try {
    if (fs.existsSync(PAYMENT_RETURN_URLS_FILE)) {
      const data = JSON.parse(fs.readFileSync(PAYMENT_RETURN_URLS_FILE, 'utf8'));
      if (data && typeof data === 'object') return data;
    }
  } catch (e) {
    console.error('Erreur lecture retours web:', e.message);
  }
  return {};
}

function savePaymentReturnUrls() {
  try {
    fs.writeFileSync(PAYMENT_RETURN_URLS_FILE, JSON.stringify(paymentReturnUrls), 'utf8');
  } catch (e) {
    console.error('Erreur écriture retours web:', e.message);
  }
}

const paymentReturnUrls = loadPaymentReturnUrls();

function loadWebhookApprovals() {
  try {
    if (fs.existsSync(WEBHOOK_APPROVALS_FILE)) {
      const data = fs.readFileSync(WEBHOOK_APPROVALS_FILE, 'utf8');
      const parsed = JSON.parse(data);
      if (Array.isArray(parsed)) return new Set(parsed);
    }
  } catch (e) {
    console.error('Erreur lecture approbations:', e.message);
  }
  return new Set();
}

function saveWebhookApprovals() {
  try {
    fs.writeFileSync(WEBHOOK_APPROVALS_FILE, JSON.stringify(Array.from(webhookApprovals)), 'utf8');
  } catch (e) {
    console.error('Erreur écriture approbations:', e.message);
  }
}

const webhookApprovals = loadWebhookApprovals();

app.post('/fedapay-webhook', (req, res) => {
  const signature = req.headers['x-fedapay-signature'];
  const rawBody = req.body;

  if (FEDAPAY_WEBHOOK_SECRET) {
    if (!signature || !verifyWebhookSignature(rawBody, signature)) {
      console.error('Signature webhook invalide');
      return res.status(401).json({ error: 'Signature invalide' });
    }
  }

  let event;
  try {
    event = JSON.parse(rawBody.toString());
  } catch {
    return res.status(400).json({ error: 'Payload invalide' });
  }

  console.log('Webhook reçu:', JSON.stringify(event, null, 2));

  const type = event?.v1?.type || event?.type || event?.event_type;
  const transaction = event?.v1?.transaction || event?.transaction;

  if (type && transaction) {
    const txId = transaction?.id;
    switch (type) {
      case 'transaction.approved':
        console.log(`Transaction approuvée: ${txId} - ${transaction.reference}`);
        webhookApprovals.add(String(txId));
        saveWebhookApprovals();
        break;
      case 'transaction.declined':
        console.log(`Transaction refusée: ${txId}`);
        webhookApprovals.delete(String(txId));
        saveWebhookApprovals();
        break;
      case 'transaction.canceled':
        console.log(`Transaction annulée: ${txId}`);
        webhookApprovals.delete(String(txId));
        saveWebhookApprovals();
        break;
      default:
        console.log(`Événement non géré: ${type}`);
    }
  } else {
    console.log('Webhook sans transaction exploitable', type || 'type inconnu');
  }

  res.status(200).json({ received: true });
});

app.get('/transaction-status/:id', async (req, res) => {
  const id = req.params.id;
  const webhookApproved = webhookApprovals.has(id);
  try {
    const result = await getFedaPayTransaction(id);
    const transaction = result?.['v1/transaction'] || result?.v1?.transaction || result?.transaction;
    const status = transaction?.status || (webhookApproved ? 'approved' : 'unknown');
    console.log(`transaction-status/${id} → status=${status}, webhook_approved=${webhookApproved}`);
    return res.json({ success: true, status, webhook_approved: webhookApproved });
  } catch {
    return res.json({ success: true, status: webhookApproved ? 'approved' : 'pending', webhook_approved: webhookApproved });
  }
});

app.listen(PORT, () => {
  console.log(`Gest-Boutique backend démarré sur le port ${PORT}`);
  console.log(`Environnement FedaPay: ${FEDAPAY_ENV}`);
  console.log(`Base URL FedaPay: ${FEDAPAY_BASE}`);
});
