//go:build windows

package handlers

// diskUsage : non implémenté sous Windows (le backend tourne sur Linux).
// Renvoie des zéros pour permettre la compilation locale.
func diskUsage(path string) (total, free, used uint64) {
	return 0, 0, 0
}
