"""Packs the whole game into one file, play.html, that runs anywhere. Run from the 300 folder: python3 tools/make_single.py"""
import base64, json, os, re
G = 'game/'; read = lambda f: open(G + f, encoding='utf8').read()
def data(n): return f"data:image/{'webp' if n.endswith('webp') else 'jpeg'};base64," + base64.b64encode(open(G + 'assets/' + n, 'rb').read()).decode()
html = read('index.html'); css = set(re.findall(r'url\(assets/([\w.-]+)\)', html))
html = re.sub(r'url\(assets/([\w.-]+)\)', lambda m: f'url({data(m[1])})', html)
blank = 'data:image/gif;base64,R0lGODlhAQABAAAAACH5BAEKAAEALAAAAAABAAEAAAICTAEAOw=='
art = {n: blank if n in css else data(n) for n in sorted(os.listdir(G + 'assets'))}
out = ['globalThis.ART = ' + json.dumps(art) + ';']
for f in ['stage', 'figures', 'parts', 'audio', 'game']:  # each module becomes a function that returns its exports
    s = read(f'js/{f}.js')
    s = re.sub(r"^import \{(.*?)\} from '\./(\w+)\.js';", lambda m: f'const {{{m[1]}}} = M_{m[2]};', s, flags=re.M)
    s = re.sub(r"^import (\w+) from '\./(\w+)\.js';", r'const \1 = M_\2.default;', s, flags=re.M)
    ex = {'stage': 'T, makeStage, makeFx, mat, mul', 'figures': 'loadParts, perseus, levy, guard, whole, giant, spartan, lerp, clamp', 'parts': 'default: D', 'audio': 'A, initAudio, setVol, suspend, play', 'game': ''}[f]
    s = re.sub(r'^export default ', 'const D = ', s, flags=re.M); s = re.sub(r'(^|; )export (?=const|function)', r'\1', s, flags=re.M)
    out.append(f'const M_{f} = (() => {{\n{s}\nreturn {{ {ex} }};\n}})();')
js = '\n'.join(out); assert '</script' not in js and not re.search(r'^(import|export) ', js, re.M)
tag = '<script type="module" src="js/game.js"></script>'; assert tag in html
html = html.replace(tag, '<script type="module">\n' + js + '\n</script>'); assert 'url(assets/' not in html
open('play.html', 'w', encoding='utf8').write(html); print('play.html', round(len(html) / 1e6, 1), 'MB')
