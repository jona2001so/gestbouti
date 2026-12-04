import re
p = 'lib/services/sync_service.dart'
s = open(p, encoding='utf-8').read()

pattern = re.compile(r'        if \(localUpdated > remoteUpdated\) \{\n(.*?)\n        \}\n        \}', re.DOTALL)
def repl(m):
    body = m.group(1)
    return body.strip('\n')
new, n = pattern.subn(repl, s)
print('replaced', n)
open(p, 'w', encoding='utf-8').write(new)
