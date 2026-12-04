import re
p = 'lib/services/sync_service.dart'
s = open(p, encoding='utf-8').read()
pat = re.compile(
    r"\((\w+)\['updatedAt'\] \?\? 0\) is int\s*\?\s*\1\['updatedAt'\] as int\s*:\s*int\.tryParse\('\$\{\1\['updatedAt'\]\}'\) \?\? 0"
)
new, n = pat.subn(lambda m: "_toInt(%s['updatedAt'])" % m.group(1), s)
print('remplacements:', n)
open(p, 'w', encoding='utf-8').write(new)
