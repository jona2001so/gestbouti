//go:build !windows

package handlers

import "syscall"

// diskUsage renvoie l'espace total/libre/utilisé du système de fichiers
// contenant path (Linux/macOS).
func diskUsage(path string) (total, free, used uint64) {
	var st syscall.Statfs_t
	if err := syscall.Statfs(path, &st); err != nil {
		return 0, 0, 0
	}
	total = st.Blocks * uint64(st.Bsize)
	free = st.Bavail * uint64(st.Bsize)
	used = total - free
	return
}
