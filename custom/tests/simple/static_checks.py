#!/usr/bin/env python3
"""Static checks for the AQGC Simple UI (no Qt needed).

Run from the repo root:  python custom/tests/simple/static_checks.py
Needs fontTools (pip install fonttools) for the font checks.
Exit code 0 = all checks passed (warnings allowed), 1 = at least one failure.
"""
import glob, json, os, re, sys, xml.etree.ElementTree as ET
# messages contain Korean / CJK text: do not crash on a Windows console with a legacy code page (cp949)
for _stream in (sys.stdout, sys.stderr):
    try:
        _stream.reconfigure(errors='replace')
    except AttributeError:
        pass

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..', '..'))
SIMPLE = os.path.join(ROOT, 'custom', 'res', 'Simple')
TS = os.path.join(ROOT, 'translations', 'qgc_simple_ko_KR.ts')
# every Simple UI language: ko_KR + vi_VN, de_DE, da_DK, pt_BR, ja_JP (custom/docs/TASK-i18n-five-languages.md), zh_TW
TS_FILES = sorted(glob.glob(os.path.join(ROOT, 'translations', 'qgc_simple_*.ts')))
def lang_of(path):
    return os.path.basename(path)[len('qgc_simple_'):-3]
QRC = os.path.join(ROOT, 'custom', 'custom.qrc')
CORE_CTX = {'FlyView': os.path.join(ROOT, 'src', 'FlightDisplay', 'FlyView.qml'),
            'MainRootWindow': os.path.join(ROOT, 'src', 'ui', 'MainRootWindow.qml')}
# C++ classes whose tr() strings the Simple UI shows (translated in qgc_simple_ko_KR.ts)
CPP_CTX = {'FlightZoneManager': os.path.join(ROOT, 'custom', 'src', 'MissionManager', 'FlightZoneManager.cpp')}
QSTR_PATTERN_CPP = r'\btr\(\s*"((?:[^"\\]|\\.)*)"\s*\)'
TR = re.compile(QSTR_PATTERN_CPP)

fails, warns = [], []
def fail(area, msg): fails.append((area, msg))
def warn(area, msg): warns.append((area, msg))

QSTR = re.compile(r'qsTr\(\s*"((?:[^"\\]|\\.)*)"\s*[,)]')   # also qsTr("%n item(s)", "", n)
def qml_strings(path):
    return QSTR.findall(open(path, encoding='utf-8').read())

# ---------------------------------------------------------------- translations
def check_translations(path=TS):
    lang = lang_of(path)
    try:
        tree = ET.parse(path)
    except ET.ParseError as e:
        fail('ts', '%s: XML parse error: %s' % (lang, e)); return {}
    ts = {}
    for ctx in tree.getroot().findall('context'):
        name = ctx.findtext('name')
        msgs = {}
        for m in ctx.findall('message'):
            src = m.findtext('source') or ''
            tr = m.find('translation')
            forms = [f.text or '' for f in tr.findall('numerusform')] if tr is not None else []
            text = ' | '.join(forms) if forms else ((tr.text or '') if tr is not None else '')
            if src in msgs:
                fail('ts', '%s: duplicate source in %s: %r' % (lang, name, src))
            if tr is None or not text.strip() or not all(f.strip() for f in forms):
                fail('ts', '%s: empty translation in %s: %r' % (lang, name, src))
            elif tr.get('type') in ('unfinished', 'obsolete', 'vanished'):
                warn('ts', '%s: %s translation in %s: %r' % (lang, tr.get('type'), name, src))
            if m.findtext('translatorcomment'):
                warn('ts', '%s: draft comment left in %s: %r' % (lang, name, src))
            if any('%n' not in f for f in forms):
                fail('ts', '%s: numerus form without %%n in %s: %r' % (lang, name, src))
            msgs[src] = forms[-1] if forms else text      # the longest (plural) form for width checks
        ts[name] = msgs
    # every qsTr in Simple QML (and the Simple-only strings in core files) is translated
    files = glob.glob(os.path.join(SIMPLE, '*.qml'))
    used = {}
    for f in files:
        ctx = os.path.splitext(os.path.basename(f))[0]
        for s in qml_strings(f):
            used.setdefault(ctx, set()).add(s)
            if s not in ts.get(ctx, {}):
                fail('ts', '%s: missing translation %s: %r' % (lang, ctx, s))
    for ctx, cpath in CORE_CTX.items():
        for s in ts.get(ctx, {}):
            if s not in qml_strings(cpath):
                fail('ts', '%s: core context %s: source %r not found in %s' % (lang, ctx, s, os.path.basename(cpath)))
    for ctx, cpath in CPP_CTX.items():      # only the strings already in the .ts must still exist in the source
        src = set(TR.findall(open(cpath, encoding='utf-8').read()))
        for s in ts.get(ctx, {}):
            if s not in src:
                warn('ts', '%s: stale entry %s: %r (text changed or removed in C++)' % (lang, ctx, s))
    # no stale entries
    for ctx, msgs in ts.items():
        if ctx in CORE_CTX or ctx in CPP_CTX:
            continue
        for s in msgs:
            if s not in used.get(ctx, set()):
                warn('ts', '%s: stale entry %s: %r (text changed or removed in QML)' % (lang, ctx, s))
    # placeholders %1..%9 match and are not duplicated / lost
    for ctx, msgs in ts.items():
        for s, t in msgs.items():
            ps, pt = sorted(re.findall(r'%[\dn]', s)), sorted(re.findall(r'%[\dn]', t))
            if ps != pt:
                fail('ts', '%s: placeholder mismatch %s: %r -> %r' % (lang, ctx, s, t))
            if re.search(r'[\x00-\x08\x0b\x0c\x0e-\x1f]', t):
                fail('ts', '%s: control character in %s: %r' % (lang, ctx, t))
            if t != t.strip() and s == s.strip():
                warn('ts', '%s: leading/trailing space added in %s: %r' % (lang, ctx, t))
            if s.startswith(' ') != t.startswith(' '):
                fail('ts', '%s: leading space differs in %s: %r -> %r' % (lang, ctx, s, t))
    return ts

# ---------------------------------------------------------------- qrc, qmldir, icons
def check_resources():
    tree = ET.parse(QRC)
    simple = None
    for q in tree.getroot().findall('qresource'):
        if q.get('prefix') == '/simple':
            simple = q
    if simple is None:
        fail('qrc', 'no /simple prefix'); return set()
    aliases = set()
    for f in simple.findall('file'):
        path = os.path.normpath(os.path.join(os.path.dirname(QRC), f.text))
        alias = f.get('alias') or f.text
        if alias in aliases:
            fail('qrc', 'duplicate alias %s' % alias)
        aliases.add(alias)
        if not os.path.isfile(path):
            fail('qrc', 'missing file for alias %s: %s' % (alias, f.text))
    for f in glob.glob(os.path.join(SIMPLE, '*.qml')):
        b = os.path.basename(f)
        if b not in aliases:
            fail('qrc', '%s not in custom.qrc /simple' % b)
    # qmldir
    qmldir = open(os.path.join(SIMPLE, 'qmldir'), encoding='utf-8').read().split('\n')
    listed = {l.split()[-1] for l in qmldir if l.strip() and not l.startswith('#')}
    for f in glob.glob(os.path.join(SIMPLE, '*.qml')):
        b = os.path.basename(f)
        if b not in listed:
            fail('qmldir', '%s not in qmldir' % b)
    for b in listed:
        if b.endswith('.qml') and not os.path.isfile(os.path.join(SIMPLE, b)):
            fail('qmldir', 'qmldir lists missing %s' % b)
    if 'qmldir' not in aliases:
        warn('qrc', 'qmldir not in /simple (singleton SimpleTheme needs it)')
    # icons referenced by name:/icon: exist and are in qrc
    icon_ref = re.compile(r'\b(?:name|icon)\s*:\s*"([a-z0-9_-]+)"')
    for f in glob.glob(os.path.join(SIMPLE, '*.qml')):
        for n in icon_ref.findall(open(f, encoding='utf-8').read()):
            if not os.path.isfile(os.path.join(SIMPLE, 'icons', n + '.svg')):
                fail('icons', '%s uses icon %r which does not exist' % (os.path.basename(f), n))
            elif 'icons/%s.svg' % n not in aliases:
                fail('icons', 'icon %s.svg not in qrc' % n)
    # icons from JS models, e.g. { icon: "help" }
    for f in glob.glob(os.path.join(SIMPLE, '*.qml')):
        for n in re.findall(r'icon\s*:\s*"([a-z0-9_-]+)"', open(f, encoding='utf-8').read()):
            if not os.path.isfile(os.path.join(SIMPLE, 'icons', n + '.svg')):
                fail('icons', '%s model icon %r missing' % (os.path.basename(f), n))
    return aliases

# ---------------------------------------------------------------- licences
def check_licenses(aliases):
    idx = os.path.join(SIMPLE, 'licenses', 'index.json')
    try:
        items = json.load(open(idx, encoding='utf-8'))
    except Exception as e:
        fail('licenses', 'index.json: %s' % e); return
    if 'licenses/index.json' not in aliases:
        fail('licenses', 'index.json not in qrc')
    names = set()
    for it in items:
        for k in ('name', 'license', 'file', 'used'):
            if k not in it:
                fail('licenses', '%s: missing key %s' % (it.get('name'), k))
        if it.get('name') in names:
            fail('licenses', 'duplicate item %s' % it.get('name'))
        names.add(it.get('name'))
        p = os.path.join(SIMPLE, 'licenses', it.get('file', ''))
        if not os.path.isfile(p):
            fail('licenses', 'missing file %s' % it.get('file'))
            continue
        if 'licenses/' + it['file'] not in aliases:
            fail('licenses', '%s not in qrc' % it['file'])
        if os.path.getsize(p) < 150:
            fail('licenses', '%s looks empty (%d bytes)' % (it['file'], os.path.getsize(p)))
        txt = open(p, encoding='utf-8').read()
        if 'License' not in txt and 'LICENSE' not in txt and 'licen' not in txt.lower():
            warn('licenses', '%s has no licence wording' % it['file'])
    for must in ('QGroundControl', 'Roboto', 'Noto Sans KR', 'Noto Sans JP', 'Noto Sans TC'):
        if not any(i['name'].startswith(must) for i in items):
            fail('licenses', 'no entry for %s' % must)

# ---------------------------------------------------------------- fonts and label widths (every language)
# Fallback order as in QGCApplication::setLanguage() (chosen at start from the loaded language): Roboto, then
# Traditional Chinese TC, JP, KR; Japanese JP, TC, KR; every other language KR, JP, TC
CJK_ORDER = {'zh_TW': ('TC', 'JP', 'KR'), 'ja_JP': ('JP', 'TC', 'KR')}
DEFAULT_CJK = ('KR', 'JP', 'TC')

def check_fonts(all_ts):
    try:
        from fontTools.ttLib import TTFont
    except ImportError:
        warn('fonts', 'fontTools not installed: font checks skipped'); return
    fdir = os.path.join(SIMPLE, 'fonts')
    fonts = {}          # weight -> {'R'|'KR'|'JP': (cmap, hmtx, unitsPerEm)}
    for w in ('Regular', 'Medium', 'Bold'):
        fonts[w] = {}
        for key, fname in (('R', 'Roboto-%s.ttf'), ('KR', 'NotoSansKR-%s.otf'), ('JP', 'NotoSansJP-%s.otf'),
                           ('TC', 'NotoSansTC-%s.otf')):
            f = TTFont(os.path.join(fdir, fname % w))
            fonts[w][key] = (f.getBestCmap(), f['hmtx'], f['head'].unitsPerEm)
            want = {'Regular': 400, 'Medium': 500, 'Bold': 700}[w]
            if f['OS/2'].usWeightClass != want:
                fail('fonts', '%s weight class %d, expected %d' % (fname % w, f['OS/2'].usWeightClass, want))

    def width(text, size, weight='Regular', lang='ko_KR'):
        chain = [fonts[weight][k] for k in ('R',) + CJK_ORDER.get(lang, DEFAULT_CJK)]
        total = 0.0
        for ch in text:
            cp = ord(ch)
            for cmap, hmtx, upem in chain:
                if cp in cmap:
                    total += hmtx[cmap[cp]][0] * size / upem
                    break
            else:
                return None
        return total

    # every character of every UI string can be drawn by the bundled fonts
    for lang, ts in all_ts.items():
        missing = {}
        for ctx, msgs in ts.items():
            for s, t in msgs.items():
                for ch in s + t:
                    if ch in '\n\t':
                        continue
                    if width(ch, 10, 'Regular', lang) is None:
                        missing.setdefault(ch, set()).add('%s: %s' % (ctx, (t or s)[:40]))
        for ch, where in missing.items():
            fail('fonts', '%s: no glyph for %r U+%04X (%s)' % (lang, ch, ord(ch), sorted(where)[0]))
    # all Hangul syllables (U+AC00..D7A3) are in the Korean subset; kana in the Japanese one
    kc, jc = fonts['Regular']['KR'][0], fonts['Regular']['JP'][0]
    gap = [cp for cp in range(0xAC00, 0xD7A4) if cp not in kc]
    if gap:
        fail('fonts', '%d Hangul syllables missing from Noto Sans KR subset' % len(gap))
    gap = [cp for cp in list(range(0x3041, 0x3097)) + list(range(0x30A1, 0x30FB)) if cp not in jc]
    if gap:
        fail('fonts', '%d kana missing from Noto Sans JP subset' % len(gap))

    # fixed-width labels (design px at 1920x1080, Normal and Large text = x1.2)
    checks = []
    for s in ('Take off', 'Start mission', 'Resume', 'Return home', 'Land', 'Pause'):
        checks.append(('Action button (S01)', 'SimpleFlyOverlay', s, 22, 'Medium', 140, 0.8))
    for s in ('ALTITUDE', 'DISTANCE', 'SPEED', 'FLIGHT TIME'):
        checks.append(('Telemetry label', 'STelemetryBar', s, 22, 'Medium', (902 - 28) / 4 - 8))
    seg = lambda W, n: (W - 8 - 4 * (n - 1)) / n - 8
    for ctx, labels, W in (('SimpleSettings', ('Metric', 'Imperial', 'Normal', 'Large', 'Fly', 'Plan'), 338),
                           ('SimpleWelcome', ('Metric', 'Imperial'), 338),
                           ('SimplePlanWizard', ('Standard · 2D map', 'High · 3D model'), 556)):
        for s in labels:
            checks.append(('Segmented (%d px, 2 items)' % W, ctx, s, 24, 'Bold', seg(W, 2), 0.8))
    for s in ('Slide to take off', 'Slide to return home', 'Slide to land', 'Slide to start'):
        ctx = 'SimpleTakeoffSheet' if s == 'Slide to take off' else 'SimpleFlyOverlay'
        # track = sheet 980 - 2 x 28 padding; text is centred +40 px and must clear the knob (6 + 156 + 8)
        checks.append(('Slide confirm (924 px track)', ctx, s, 28, 'Medium', 924 + 2 * 40 - 2 * (6 + 156 + 8)))
    checks += EXTRA_WIDTH_CHECKS
    for scale, tag in ((1.0, 'Normal'), (1.2, 'Large')):
        for area, ctx, s, size, wgt, avail, *opt in checks:
            fit = opt[0] if opt else 1.0          # SText.fit: the label may shrink to this share of its size
            for lang, ts in [('en', {})] + sorted(all_ts.items()):
                txt = ts.get(ctx, {}).get(s, s)
                w = width(txt, size * scale, wgt, lang)
                if w is None or w <= avail:
                    continue
                ratio = (w - avail) / avail * 100
                if w * fit <= avail:        # SText.fitMin: shrinks to fit (shown so the list stays short)
                    warn('width', '%s [%s, %s text] %r shrinks to %.0f%% of its size' % (area, lang, tag, txt, avail / w * 100))
                    continue
                (fail if tag == 'Normal' else warn)(
                    'width', '%s [%s, %s text] %r = %.0f px > %.0f px (+%.0f%%)' % (area, lang, tag, txt, w, avail, ratio))
    # Task 44648 (Figma v1.2 §8-A 7, §4): a fly-screen alert title is one line in a row of at most 760 px. The title
    # starts at 68 px (icon) and leaves 16 px at the end; a row with a detail has the chevron (34 px), a warn row the
    # close button (64 px). The title elides, so a longer one is a warning (Normal text only; Large text elides more).
    titles = set()
    raw = open(os.path.join(SIMPLE, 'SimpleFlyOverlay.qml'), encoding='utf-8').read()
    for m in re.finditer(r'(?<![\w.])SBanner\s*\{', raw):
        depth, i = 0, m.end() - 1
        while i < len(raw):
            depth += {'{': 1, '}': -1}.get(raw[i], 0)
            if depth == 0:
                break
            i += 1
        block = raw[m.start():i + 1]
        tm = re.search(r'\n\s*title:(.*?)(?=\n\s*[A-Za-z_.]+\s*:|\n\s*\})', block, flags=re.S)
        if tm:
            titles.update(re.findall(r'qsTr\("((?:[^"\\]|\\.)*)"\)', tm.group(1)))
    avail = 760 - 68 - 16 - 34 - 64
    for lang, ts in [('en', {})] + sorted(all_ts.items()):
        for src in sorted(titles):
            txt = re.sub(r'%\d', '99', ts.get('SimpleFlyOverlay', {}).get(src, src) or src)
            w = width(txt, 26, 'Bold', lang)
            if w is not None and w > avail:
                warn('width', 'Alert title [%s] %r = %.0f px > %d px (elided)' % (lang, txt, w, avail))
    if not titles:
        fail('width', 'no SBanner titles found in SimpleFlyOverlay.qml (alert title check)')

    # general: much wider than English for short labels (likely buttons / chips). Korean: one warning per label;
    # the other languages: a count per language (run with --widths to list them).
    for lang, ts in sorted(all_ts.items()):
        grown = []
        for ctx, msgs in ts.items():
            for s, t in msgs.items():
                if len(s) <= 16 and '%' not in s:
                    we, wt = width(s, 24, 'Medium', lang), width(t, 24, 'Medium', lang)
                    if we and wt and wt > we * 1.35 and wt - we > 30:
                        grown.append('short label grows in %s %s: %r %.0f px -> %r %.0f px' % (lang, ctx, s, we, t, wt))
        if lang == 'ko_KR' or '--widths' in sys.argv:
            for g in grown:
                warn('width', g)
        elif grown:
            warn('width', '%s: %d short labels are 35%%+ wider than English (run with --widths to list)' % (lang, len(grown)))

# Labels that Figma shortened or let wrap in the translated screens (TASK-i18n-five-languages.md §3.5):
# (area, context, source, design font px, weight, available px[, fit = smallest share of the size SText may shrink to])
EXTRA_WIDTH_CHECKS = [
    # S17 / S102 / S103: SHoldButton in a payload card (panel 640 - 2 x 16 margins - card 2 x 20 - button 56)
    ('Hold button (payload card)', 'SimplePayloadPanel', 'Hold 2 s to stop', 26, 'Bold', 512),
    ('Hold button (payload card)', 'SimplePayloadPanel', 'Hold 2 s to stop · %1 of %2 lines left', 26, 'Bold', 512),
    ('Hold button (payload card)', 'SimplePayloadPanel', 'Hold 2 s to drop the life jacket', 26, 'Bold', 512),
    # S02 compass hint, S28 position-hold note, S78 emergency-stop note: wrapped text (Figma allows 2 lines),
    # S05 status pill: grows with its text. Not width-limited here; compared on the device / mock run.
]

# ---------------------------------------------------------------- desktop-only QML types
# A QML type registered only in desktop builds (#ifndef __mobile__ in QGCApplication.cc) fails the whole file that
# names it on Android, even inside an inactive Loader, and every file that uses that file: on 2026-11-23 the Simple
# UI did not appear at all on the smart controller (SimpleSetupFirmware -> SimpleVehicleSetup -> SimpleRoot).
# Such a type may be named only in a wrapper file that is loaded with Loader.source / setSource on desktop.
DESKTOP_ONLY_WRAPPERS = {'SimpleFirmwareController.qml'}

def desktop_only_types():
    types, stack = set(), []
    for line in open(os.path.join(ROOT, 'src', 'QGCApplication.cc'), encoding='utf-8', errors='replace'):
        s = line.strip()
        if s.startswith('#if'):
            stack.append(bool(re.match(r'#if(ndef\s+__mobile__|\s+!\s*defined\s*\(\s*__mobile__\s*\))', s)))
        elif s.startswith('#endif') and stack:
            stack.pop()
        elif s.startswith('#else') and stack:
            stack[-1] = False
        elif any(stack):
            m = re.search(r'qmlRegister\w*<\w+>\s*\([^,]+,[^,]+,[^,]+,\s*"(\w+)"', s)
            if m:
                types.add(m.group(1))
    return types

def check_platform_types():
    types = desktop_only_types()
    if not types:
        warn('platform', 'no desktop-only QML types found in QGCApplication.cc (parser out of date?)')
        return
    use = re.compile(r'(?<![\w.])(%s)\s*\{' % '|'.join(sorted(types)))
    for f in sorted(glob.glob(os.path.join(SIMPLE, '*.qml'))):
        if os.path.basename(f) in DESKTOP_ONLY_WRAPPERS:
            continue
        code = re.sub(r'//[^\n]*|/\*.*?\*/', '', open(f, encoding='utf-8').read(), flags=re.S)
        for m in use.finditer(code):
            fail('platform', '%s names desktop-only type %s: Android cannot compile the file (move it to a wrapper '
                 'loaded with Loader.setSource, see SimpleFirmwareController.qml)' % (os.path.basename(f), m.group(1)))

# QML features newer than the file's "import QtQuick 2.x": the engine refuses the whole file at run time (2026-12-10:
# Binding.restoreMode under QtQuick 2.12 kept SimpleFlyOverlay from loading; unit tests do not load that file).
# (property revisions only: language features such as inline components work with any import version in Qt 5.15)
QML_MIN_MINOR = [(re.compile(r'\brestoreMode\s*:'), 14, 'Binding.restoreMode')]

def check_qml_import_versions():
    for f in sorted(glob.glob(os.path.join(SIMPLE, '*.qml'))):
        text = open(f, encoding='utf-8').read()
        m = re.search(r'^import\s+QtQuick\s+2\.(\d+)', text, re.M)
        if not m:
            continue
        minor = int(m.group(1))
        code = re.sub(r'//[^\n]*|/\*.*?\*/', '', text, flags=re.S)
        for rx, need, name in QML_MIN_MINOR:
            if minor < need and rx.search(code):
                fail('qml', '%s uses %s, which needs QtQuick 2.%d (file imports 2.%d): the file fails to load'
                     % (os.path.basename(f), name, need, minor))

# ---------------------------------------------------------------- safety patterns (code review round 5, 2026-12-06)
# Each rule stands for a class of defects the reviews found more than once; the rule makes the whole class fail here,
# not only the line a review reported (custom/docs/REVIEW-defect-classes.md).
# Settings that change how the drone is flown or linked: their SSettingRow must be locked while the motors run.
# commands without a position that the Simple UI sets directly (20 = NAV_RETURN_TO_LAUNCH)
NO_POSITION_COMMANDS = {'20'}
ARMED_LOCK_TOKENS = ['virtualJoystick', 'virtualJoystickAutoCenterThrottle', 'gotoAltitudeReference',
                     'autoConnectUDP', 'autoConnectRTKGPS', 'surveyInAccuracyLimit', 'surveyInMinObservationDuration',
                     'setSerial']

def _qml_code(path):
    """QML text without comments and string contents (braces inside text do not count)."""
    t = open(path, encoding='utf-8').read()
    t = re.sub(r'//[^\n]*|/\*.*?\*/', '', t, flags=re.S)
    return re.sub(r'"(?:[^"\\\n]|\\.)*"', '""', t)

def _blocks(code, type_name):
    """(line, text) of every `type_name {` block, braces matched."""
    out = []
    for m in re.finditer(r'(?<![\w.])%s\s*\{' % type_name, code):
        depth, i = 0, m.end() - 1
        while i < len(code):
            if code[i] == '{':
                depth += 1
            elif code[i] == '}':
                depth -= 1
                if depth == 0:
                    break
            i += 1
        out.append((code.count('\n', 0, m.start()) + 1, code[m.start():i + 1]))
    return out

def check_safety_patterns():
    for f in sorted(glob.glob(os.path.join(SIMPLE, '*.qml'))):
        name, code = os.path.basename(f), _qml_code(f)
        # 1. a press that starts a slide or a hold must also end on a cancelled touch (round 5 #7: a knob left at
        #    the end confirmed on a later tap)
        for line, b in _blocks(code, 'MouseArea'):
            if re.search(r'drag\.target|onPressed|onPressAndHold', b) and 'onCanceled' not in b:
                fail('safety', '%s:%d MouseArea starts a drag / hold but has no onCanceled' % (name, line))
        # 2. flight-affecting settings rows carry an armed lock (round 4 #2, round 5 #1)
        for line, b in _blocks(code, 'SSettingRow'):
            hit = [t for t in ARMED_LOCK_TOKENS if re.search(r'(?<!\w)%s(?!\w)' % t, b)]
            if hit and not re.search(r'\blocked\s*:', b):
                fail('safety', '%s:%d SSettingRow changes %s without an armed lock (locked:)' % (name, line, hit[0]))
        # 3. link-loss handling turned off must be turned on again in the same file (round 5 #4)
        if re.search(r'autoDisconnect\s*=\s*true', code) and not re.search(r'autoDisconnect\s*=\s*false', code):
            fail('safety', '%s sets autoDisconnect = true and never back to false' % name)
        if (re.search(r'setCommunicationLostEnabled\s*\(\s*false', code)
                and not re.search(r'setCommunicationLostEnabled\s*\(\s*true', code)):
            fail('safety', '%s turns link-loss detection off and never on again' % name)
        # 5. the end of a plan / fence / rally sync is not success: read sendComplete(error) / sendPlanComplete
        #    (round 5 #10: "Sent" / "Uploaded" shown although the drone refused the fence)
        for m in re.finditer(r'on(?:Sync)?InProgressChanged[^\n]*', code):
            if re.search(r'=\s*true\b|"done"|"sent"', m.group(0)):
                fail('safety', '%s:%d reads success from the end of syncInProgress / inProgress'
                     % (name, code.count('\n', 0, m.start()) + 1))
        # 4. a mission item's command set to anything but a command without a position needs a position hint first,
        #    or the core copies an unset hint (NaN, or 0 N 0 E on Android; round 5 #8)
        for m in re.finditer(r'\.command\s*=(?!=)\s*([^\n;}]+)', code):
            val = m.group(1).strip()
            if val in NO_POSITION_COMMANDS:
                continue
            before = code[max(0, m.start() - 600):m.start()]
            if 'setMapCenterHintForCommandChange' not in before:
                fail('safety', '%s:%d sets a mission command (%s) without setMapCenterHintForCommandChange'
                     % (name, code.count('\n', 0, m.start()) + 1, val))
        # 6. "the drone's plan was read" is initialConnectComplete: PlanMasterController forces
        #    initialPlanRequestComplete true when the drone becomes active, before anything was read (round 5 #9)
        for m in re.finditer(r'initialPlanRequestComplete', code):
            fail('safety', '%s:%d uses initialPlanRequestComplete (forced true at connect): use initialConnectComplete'
                 % (name, code.count('\n', 0, m.start()) + 1))
        # 7. a height limit is the app maximum AND the drone's altitude fence: a page that reads guidedMaximumAltitude
        #    must also use fenceCeilingM / maxAltM (round 5 #12: Go here above FENCE_ALT_MAX refused, progress shown)
        if re.search(r'guidedMaximumAltitude\.rawValue', code) and not re.search(r'\b(fenceCeilingM|maxAltM)\b', code):
            fail('safety', '%s reads guidedMaximumAltitude without the drone altitude fence (fenceCeilingM / maxAltM)' % name)
        # 8. a raw command (sendCommand) is sent once by the core and a duplicate is dropped while one waits: the page
        #    must read the answer (onMavCommandResult) and retry (round 6 #1: S81 RC calibration start / end lost)
        if re.search(r'\.sendCommand\(', code) and 'onMavCommandResult' not in code:
            fail('safety', '%s sends a raw command without reading its answer (onMavCommandResult)' % name)
        # 9. connecting / disconnecting / changing a link deletes or replaces the drone link: the page must lock it
        #    while the motors run (round 6 #3: S93 Disconnect in flight deleted the vehicle without a link-lost alert)
        if (re.search(r'createConnectedLink\(|\.link\.disconnect\(|disconnectAll\(|removeConfiguration\(|endConfigurationEditing\(', code)
                and not re.search(r'\barmed\b', code)):
            fail('safety', '%s connects / disconnects / changes a link without an armed lock' % name)
        # 10. a text input saves on editingFinished, which also fires when the field is disabled (armed lock): the
        #     handler must check that the field is still enabled (round 6 #6: half-typed station IP saved on arming)
        for line, blk in _blocks(code, 'TextInput'):
            m = re.search(r'onEditingFinished\s*:[^\n]*', blk)
            if m and 'enabled' not in m.group(0):
                fail('safety', '%s:%d TextInput saves on editingFinished without checking enabled' % (name, line))
        # 11. map.center read in QML is a live reference that follows the map: passed on as a value to keep (a corner,
        #     a point) it moves with every later pan (round 6 #5: My zone corners collapsed to the centre)
        for m in re.finditer(r'\(\s*(?:[\w]+\.)*map\.center\s*[,)]', code, flags=re.I):
            fail('safety', '%s:%d passes map.center on as a live reference: copy it (QtPositioning.coordinate)'
                 % (name, code.count('\n', 0, m.start()) + 1))
        # 12. FactPanelController (and its subclasses) keeps the active drone it was created with: with two drones the
        #     active one can change from A to B while parameters stay ready, and A is deleted (round 5 cut V18: arming B
        #     crashed). Use SFactLoader, or build the holder again on a vehicle change. SimpleSetup* pages live only
        #     in the Vehicle setup content Loader, which is built again for another drone.
        fpc_re = (r'(?<![\w.])(?:FactPanelController|ParameterEditorController|APMSensorsComponentController|'
                  r'APMMissionComponentController)\s*\{')
        if name != 'SFactLoader.qml' and not name.startswith('SimpleSetup') and re.search(fpc_re, code):
            spans = []
            for line, blk in _blocks(code, 'Loader'):
                if not re.search(fpc_re, blk):
                    continue
                spans.append(blk)
                lid = re.search(r'\bid\s*:\s*(\w+)', blk)
                if not lid or not re.search(r'\b%s\.active\s*=\s*false' % lid.group(1), code):
                    fail('safety', '%s:%d Loader holds a FactPanelController but is not built again for another '
                         'active drone (use SFactLoader)' % (name, line))
            for _, blk in _blocks(code, 'SFactLoader'):
                spans.append(blk)
            rest = code
            for blk in spans:
                rest = rest.replace(blk, '')
            if re.search(fpc_re, rest) and not re.search(r'(?:on_?VehChanged|onVehicleChanged)[\s\S]{0,400}?\.active\s*=\s*false', code):
                fail('safety', '%s creates a FactPanelController outside a Loader that is built again for another '
                     'active drone (use SFactLoader)' % name)

def check_mount_control_yaw():
    """#17595 / round 10 backlog item 18: on ArduPilot a DO_MOUNT_CONTROL that the FC handles itself (no route to the
    gimbal component) turns the whole vehicle to param3 when the mount has no yaw axis (Guided, Auto, RTL). A function
    of CodevCameraControl that sends DO_MOUNT_CONTROL must, on ArduPilot, either try the gimbal manager first for
    every firmware (_sendGimbalManagerPitchYaw returns true for a mount without a pan axis) or not send at all."""
    path = os.path.join(ROOT, 'src', 'Camera', 'CodevCameraControl.cc')
    code = open(path, encoding='utf-8').read()
    for m in re.finditer(r'^[^\s/][^\n]*CodevCameraControl::(\w+)\([^)]*\)[^\n{]*\n\{(.*?)\n\}\n', code, flags=re.M | re.S):
        fn, body = m.group(1), m.group(2)
        if not re.search(r'sendMavCommandWithTarget\(\s*MAV_CMD_DO_MOUNT_CONTROL', body):
            continue
        guarded_all = re.search(r'if\s*\(\s*_sendGimbalManagerPitchYaw\(', body)
        apm_never = re.search(r'if\s*\(\s*!\s*_vehicle->px4Firmware\(\)\s*\)\s*\{[^}]*return;', body)
        if not (guarded_all or apm_never):
            fail('safety', 'CodevCameraControl::%s sends DO_MOUNT_CONTROL on ArduPilot without the no-pan-mount guard '
                 '(#17595: the FC turns the vehicle to param3)' % fn)


# Drone actions every pilot needs: each must still be called from a Simple page (class 16, round 6 #9: the parachute
# deploy went with the classic toolbar and nothing called Vehicle.deployParachute any more)
MUST_REACH = ['deployParachute', 'actionEmergencyStop', 'actionRTL', 'actionLand', 'actionPause', 'actionTakeoff',
              'actionStartMission', 'actionChangeAlt', 'actionGoto', 'actionArm']

def check_must_reach():
    code = ''.join(_qml_code(f) for f in glob.glob(os.path.join(SIMPLE, '*.qml')))
    for name in MUST_REACH:
        if not re.search(r'\.%s\b' % name, code):
            fail('safety', 'no Simple page calls %s any more (MUST_REACH): give it a Simple place or remove it from '
                 'the list with a recorded decision' % name)


def check_android_backup():
    """Round 5 #15: on Android the app settings hold the MAVLink signing key and the SecureStore values without
    encryption (Keystore TODO), so the app must not allow adb / cloud backup of its data."""
    path = os.path.join(ROOT, 'android', 'AndroidManifest.xml')
    app = re.search(r'<application\s[^>]*>', open(path, encoding='utf-8').read())
    if not app or 'android:allowBackup="false"' not in app.group(0) or 'android:fullBackupContent="false"' not in app.group(0):
        fail('security', 'android/AndroidManifest.xml: <application> needs android:allowBackup="false" and '
             'android:fullBackupContent="false" (signing key and passwords are plain on Android)')

def main():
    all_ts = {lang_of(p): check_translations(p) for p in TS_FILES}
    check_platform_types()
    check_qml_import_versions()
    check_safety_patterns()
    check_must_reach()
    check_mount_control_yaw()
    check_android_backup()
    aliases = check_resources()
    check_licenses(aliases)
    check_fonts(all_ts)
    for area, m in warns:
        print('WARN  [%s] %s' % (area, m))
    for area, m in fails:
        print('FAIL  [%s] %s' % (area, m))
    print('\n%d failures, %d warnings' % (len(fails), len(warns)))
    return 1 if fails else 0

if __name__ == '__main__':
    sys.exit(main())
