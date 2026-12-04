p = 'lib/data/sembast_database.dart'
lines = open(p, encoding='utf-8').read().split('\n')
start = None
end = None
for i, line in enumerate(lines):
    if line.strip().startswith('String? _storeIdFromFileName(String path) {'):
        start = i
        break
for i, line in enumerate(lines):
    if line.strip().startswith('int? _asInt(dynamic v) {'):
        end = i
        break
assert start is not None and end is not None, (start, end)
# Remove from start up to (but not including) end, keep the blank line handling
new_lines = lines[:start] + lines[end:]
open(p, 'w', encoding='utf-8').write('\n'.join(new_lines))
print('removed lines', start+1, 'to', end, '(', end-start, 'lines )')
