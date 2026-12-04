p = 'landing/index.html'
s = open(p, encoding='utf-8').read()
start = s.find('  <!-- Pr')
if start != -1:
    s = s[:start] + '  <script src="script.js"></script>\n</body>\n</html>\n'
open(p, 'w', encoding='utf-8').write(s)
print('done; len', len(s))
