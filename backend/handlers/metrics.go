package handlers

import (
	"database/sql"
	"net/http"
	"os"
	"runtime"
	"strconv"
	"strings"
	"time"

	"gestboutique-backend/database"
)

// GetSystemMetrics renvoie les métriques système (CPU, RAM, disque), du
// processus backend (mémoire Go, goroutines, GC) et de la base de données.
// Protégé par l'authentification administrateur (voir main.go).
func GetSystemMetrics(w http.ResponseWriter, r *http.Request) {
	m := map[string]interface{}{}

	// ── Système ───────────────────────────────────────────
	m["cpuCount"] = runtime.NumCPU()
	if load := readLoadAvg(); load != nil {
		m["load1"], m["load5"], m["load15"] = load[0], load[1], load[2]
	}
	m["cpuPercent"] = cpuPercent()

	mem := readMeminfo()
	toBytes := func(kb uint64) uint64 { return kb * 1024 }
	m["memTotalBytes"] = toBytes(mem["MemTotal"])
	m["memAvailableBytes"] = toBytes(mem["MemAvailable"])
	m["memUsedBytes"] = toBytes(mem["MemTotal"] - mem["MemAvailable"])
	m["swapTotalBytes"] = toBytes(mem["SwapTotal"])
	m["swapFreeBytes"] = toBytes(mem["SwapFree"])
	m["swapUsedBytes"] = toBytes(mem["SwapTotal"] - mem["SwapFree"])

	if total, free, used := diskUsage("/"); total > 0 {
		m["diskTotalBytes"] = total
		m["diskFreeBytes"] = free
		m["diskUsedBytes"] = used
	}
	m["uptimeSeconds"] = readUptime()

	// ── Processus backend (Go) ────────────────────────────
	var ms runtime.MemStats
	runtime.ReadMemStats(&ms)
	m["procRssBytes"] = processRSSKb() * 1024
	m["goAllocBytes"] = ms.Alloc
	m["goSysBytes"] = ms.Sys
	m["goHeapInuseBytes"] = ms.HeapInuse
	m["goroutines"] = runtime.NumGoroutine()
	m["gcCount"] = ms.NumGC

	// ── Base de données ──────────────────────────────────
	m["database"] = dbMetrics()

	respondSuccess(w, m)
}

func readLoadAvg() []float64 {
	b, err := os.ReadFile("/proc/loadavg")
	if err != nil {
		return nil
	}
	f := strings.Fields(string(b))
	if len(f) < 3 {
		return nil
	}
	out := make([]float64, 3)
	for i := 0; i < 3; i++ {
		out[i], _ = strconv.ParseFloat(f[i], 64)
	}
	return out
}

// cpuPercent mesure l'utilisation CPU globale en échantillonnant /proc/stat.
func cpuPercent() float64 {
	sample := func() (idle, total uint64) {
		b, err := os.ReadFile("/proc/stat")
		if err != nil {
			return 0, 0
		}
		first := strings.SplitN(string(b), "\n", 2)[0]
		fields := strings.Fields(first)
		if len(fields) < 5 || fields[0] != "cpu" {
			return 0, 0
		}
		var vals [10]uint64
		for i := 1; i < len(fields) && i-1 < 10; i++ {
			v, _ := strconv.ParseUint(fields[i], 10, 64)
			vals[i-1] = v
		}
		idle = vals[3] + vals[4] // idle + iowait
		for _, v := range vals {
			total += v
		}
		return
	}
	idle1, tot1 := sample()
	time.Sleep(150 * time.Millisecond)
	idle2, tot2 := sample()
	dt := float64(tot2 - tot1)
	if dt <= 0 {
		return 0
	}
	pct := (1 - float64(idle2-idle1)/dt) * 100
	if pct < 0 {
		pct = 0
	}
	if pct > 100 {
		pct = 100
	}
	return pct
}

func readMeminfo() map[string]uint64 {
	out := map[string]uint64{}
	b, err := os.ReadFile("/proc/meminfo")
	if err != nil {
		return out
	}
	for _, line := range strings.Split(string(b), "\n") {
		f := strings.Fields(line)
		if len(f) >= 2 {
			key := strings.TrimSuffix(f[0], ":")
			v, err := strconv.ParseUint(f[1], 10, 64)
			if err == nil {
				out[key] = v
			}
		}
	}
	return out
}

func readUptime() float64 {
	b, err := os.ReadFile("/proc/uptime")
	if err != nil {
		return 0
	}
	f := strings.Fields(string(b))
	if len(f) == 0 {
		return 0
	}
	v, _ := strconv.ParseFloat(f[0], 64)
	return v
}

func processRSSKb() uint64 {
	b, err := os.ReadFile("/proc/self/status")
	if err != nil {
		return 0
	}
	for _, line := range strings.Split(string(b), "\n") {
		if strings.HasPrefix(line, "VmRSS:") {
			f := strings.Fields(line)
			if len(f) >= 2 {
				v, _ := strconv.ParseUint(f[1], 10, 64)
				return v
			}
		}
	}
	return 0
}

// dbMetrics lit les statuts/variables MySQL (résilient : renvoie {} en cas
// d'indisponibilité) et la taille de la base.
func dbMetrics() map[string]interface{} {
	out := map[string]interface{}{}
	if database.DB == nil {
		return out
	}

	status := queryKeyValue("SHOW GLOBAL STATUS", 2)
	if v, ok := status["Threads_connected"]; ok {
		out["connections"] = v
	}
	if v, ok := status["Threads_running"]; ok {
		out["threadsRunning"] = v
	}
	if v, ok := status["Uptime"]; ok {
		out["uptimeSeconds"] = v
	}
	if v, ok := status["Questions"]; ok {
		out["questions"] = v
	}
	if v, ok := status["Innodb_row_lock_current_waits"]; ok {
		out["rowLockWaits"] = v
	}
	if v, ok := status["Innodb_buffer_pool_pages_free"]; ok {
		out["bufferPoolFreePages"] = v
	}
	if v, ok := status["Innodb_buffer_pool_pages_total"]; ok {
		out["bufferPoolTotalPages"] = v
	}
	if v, ok := status["Aborted_connects"]; ok {
		out["abortedConnects"] = v
	}

	vars := queryKeyValue("SHOW GLOBAL VARIABLES", 2)
	if v, ok := vars["max_connections"]; ok {
		out["maxConnections"] = v
	}
	if v, ok := vars["innodb_buffer_pool_size"]; ok {
		out["bufferPoolSizeBytes"] = v
	}
	if v, ok := vars["innodb_flush_log_at_trx_commit"]; ok {
		out["flushLogAtTrxCommit"] = v
	}
	if v, ok := vars["version"]; ok {
		out["version"] = v
	}

	var size sql.NullInt64
	if err := database.DB.QueryRow(
		"SELECT COALESCE(SUM(data_length + index_length), 0) FROM information_schema.tables WHERE table_schema = DATABASE()",
	).Scan(&size); err == nil && size.Valid {
		out["sizeBytes"] = size.Int64
	}

	// Processus du SGBD (mariadbd/mysqld) : RAM et temps CPU.
	if proc := dbProcessMetrics(); len(proc) > 0 {
		out["procRssBytes"] = proc["rssBytes"]
		out["procCpuSeconds"] = proc["cpuSeconds"]
		if pid, ok := proc["pid"]; ok {
			out["pid"] = pid
		}
	}

	return out
}

// dbProcessMetrics lit la RAM (RSS) et le temps CPU du processus du SGBD
// (mariadbd/mysqld) quand il tourne sur la même machine.
func dbProcessMetrics() map[string]interface{} {
	out := map[string]interface{}{}
	entries, err := os.ReadDir("/proc")
	if err != nil {
		return out
	}
	for _, e := range entries {
		if !e.IsDir() {
			continue
		}
		pid := e.Name()
		if pid == "" || pid[0] < '0' || pid[0] > '9' {
			continue
		}
		commB, err := os.ReadFile("/proc/" + pid + "/comm")
		if err != nil {
			continue
		}
		comm := strings.TrimSpace(string(commB))
		if comm != "mariadbd" && comm != "mysqld" {
			continue
		}

		var rssKb uint64
		if stB, err := os.ReadFile("/proc/" + pid + "/status"); err == nil {
			for _, line := range strings.Split(string(stB), "\n") {
				if strings.HasPrefix(line, "VmRSS:") {
					f := strings.Fields(line)
					if len(f) >= 2 {
						rssKb, _ = strconv.ParseUint(f[1], 10, 64)
					}
				}
			}
		}

		var cpuTicks uint64
		if stB, err := os.ReadFile("/proc/" + pid + "/stat"); err == nil {
			s := string(stB)
			// Le nom de commande peut contenir des espaces/parenthèses :
			// on repère la fin avec le dernier ')'.
			if i := strings.LastIndex(s, ")"); i >= 0 {
				fields := strings.Fields(s[i+1:])
				// Après ')': 0=state, 11=utime, 12=stime
				if len(fields) > 12 {
					u, _ := strconv.ParseUint(fields[11], 10, 64)
					v, _ := strconv.ParseUint(fields[12], 10, 64)
					cpuTicks = u + v
				}
			}
		}

		const hz = 100 // clock ticks par seconde (usuel sous Linux)
		out["rssBytes"] = rssKb * 1024
		out["cpuSeconds"] = float64(cpuTicks) / hz
		out["pid"] = pid
		break
	}
	return out
}

// queryKeyValue exécute une requête renvoyant deux colonnes (clé, valeur) et
// la transforme en map[string]string.
func queryKeyValue(query string, cols int) map[string]string {
	out := map[string]string{}
	rows, err := database.DB.Query(query)
	if err != nil {
		return out
	}
	defer rows.Close()
	for rows.Next() {
		var k, v string
		if err := rows.Scan(&k, &v); err == nil {
			out[k] = v
		}
	}
	return out
}
