// Admin Panel Script - Statistics Fetching

document.addEventListener('DOMContentLoaded', function() {
  // Initialiser le tableau de bord
  loadDashboardStats();
  
  // Bouton pour rafraîchir les stats boutiques
  document.querySelector('.btn-filters').addEventListener('click', loadStoreStats);
});

/**
 * Charger les statistiques globales du tableau de bord
 */
async function loadDashboardStats() {
  try {
    // Récupérer toutes les statistiques en parallèle
    const [storesResp, ordersResp, clientsResp, revenueResp] = await Promise.all([
      fetch('/api/stores'),
      fetch('/api/orders?page=1&perPage=1'),
      fetch('/api/clients?page=1&perPage=1'),
      fetch('/api/admin/db-size')
    ]);
    
    const storesData = await storesResp.json();
    const ordersData = await ordersResp.json();
    const clientsData = await clientsResp.json();
    const dbData = await revenueResp.json();
    
    // Mettre à jour le tableau de bord
    document.getElementById('total-stores').textContent = storesData.length || 0;
    document.getElementById('total-orders').textContent = ordersData.totalItems || 0;
    document.getElementById('total-clients').textContent = clientsData.totalItems || 0;
    document.getElementById('total-revenue').textContent = 
      (dbData.totalSize ? formatCurrency(dbData.totalSize) : '0 FCFA');
    
  } catch (error) {
    console.error('Erreur chargement stats:', error);
    showError('Impossible de charger les statistiques');
  }
}

/**
 * Charger les statistiques par boutique
 */
async function loadStoreStats() {
  try {
    const storesResp = await fetch('/api/stores');
    const storesData = await storesResp.json();
    
    if (!storesData || storesData.length === 0) {
      document.getElementById('store-table-body').innerHTML = 
        '<tr><td colspan="5" style="text-align:center;">Aucune boutique enregistrée</td></tr>';
      return;
    }
    
    // Récupérer les stats pour chaque boutique
    const storePromises = storesData.map(store => 
      fetch(`/api/stores/${store.id}?includeStats=true`).then(r => r.json())
    );
    
    const storeStats = await Promise.all(storePromises);
    
    const tableBody = document.getElementById('store-table-body');
    tableBody.innerHTML = '';
    
    storeStats.forEach((stats, index) => {
      const row = document.createElement('tr');
      row.innerHTML = `
        <td>${storesData[index].name || 'Non nommée'}</td>
        <td>${stats.totalOrders || 0}</td>
        <td>${formatCurrency(stats.totalRevenue || 0)}</td>
        <td>${stats.clientCount || 0}</td>
        <td><span class="badge ${stats.lastActivityAt ? 'bg-success' : 'bg-secondary'}">
          ${stats.lastActivityAt ? 'Actif' : 'Inactif'}
        </span></td>
      `;
      tableBody.appendChild(row);
    });
    
    // Afficher la section et cacher le dashboard
    document.getElementById('dashboard').style.display = 'none';
    document.getElementById('store-stats').style.display = 'block';
    
  } catch (error) {
    console.error('Erreur chargement stats boutiques:', error);
    showError('Impossible de charger les statistiques par boutique');
  }
}

/**
 * Formater un nombre en devise FCFA
 * @param {number} amount - Montant en centimes ou unité
 * @returns {string} - Chaîne formatée
 */
function formatCurrency(amount) {
  if (amount === 0 || amount === undefined) return '0 FCFA';
  const num = Number(amount);
  if (isNaN(num)) return '0 FCFA';
  
  if (num >= 1000000) {
    return (num / 1000000).toFixed(1) + 'M FCFA';
  } else if (num >= 1000) {
    return (num / 1000).toFixed(0) + 'k FCFA';
  }
  return num.toLocaleString('fr') + ' FCFA';
}

/**
 * Afficher un message d'erreur
 * @param {string} message - Message d'erreur
 */
function showError(message) {
  console.error(message);
  alert('Erreur: ' + message);
}