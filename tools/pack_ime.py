# -*- coding: utf-8 -*-
"""打包「系统输入法修复版」VPK：新编译引擎 eboot.bin + 恢复 Keyboard 调用的 index.lua + 中文 TTF 字库。"""
import io, os, re, zipfile, hashlib, sqlite3
from fontTools import subset
from fontTools.ttLib import TTFont

S = io.open('fnc_vpk_ime/index.lua', encoding='utf-8').read()
EBOOT = r'C:\vitasdk\lpp-src\eboot_safe.bin'

# ---- 字库：界面字符 + ASCII + GB2312 全汉字 ----
chars = set(re.findall(r'[^\x00-\x7f]', S))
chars |= set(chr(i) for i in range(0x20, 0x7f))
chars |= set('ⅠⅡⅢ「」：，。、（）／＋－×□△○')
for hi in range(0xb0, 0xf8):
    for lo in range(0xa1, 0xff):
        try:
            chars.add(bytes([hi, lo]).decode('gb2312'))
        except Exception:
            pass
text = ''.join(sorted(chars))
opt = subset.Options()
opt.name_IDs = ['*']; opt.name_legacy = True; opt.name_languages = ['*']
opt.layout_features = ['*']; opt.notdef_outline = True; opt.recommended_glyphs = True
f = subset.load_font(r'C:\Windows\Fonts\simhei.ttf', opt)
sub = subset.Subsetter(options=opt)
sub.populate(text=text)
sub.subset(f)
subset.save_font(f, 'cjk.ttf', opt)
ttf = open('cjk.ttf', 'rb').read()
cm = TTFont('cjk.ttf').getBestCmap()
miss = [c for c in text if ord(c) not in cm]
assert not miss, '字库缺字: %s' % miss
print('字体字符', len(text), 'cjk.ttf', len(ttf), 'B，字形', len(cm))

c = sqlite3.connect('device_app.db')
titles = [r[0] for r in c.execute('SELECT title FROM tbl_appinfo_icon WHERE title IS NOT NULL')]
zh = set(re.findall(r'[^\x00-\x7f]', ' '.join(titles)))
assert not [x for x in zh if ord(x) not in cm], '气泡名有缺字'
print('设备气泡名非ASCII', len(zh), '字库缺 0')

eboot = open(EBOOT, 'rb').read()
assert eboot[:4] == b'SCE\x00', 'eboot.bin 不是 FSELF'
print('新引擎 eboot.bin', len(eboot), 'B，MD5', hashlib.md5(eboot).hexdigest())

orig = zipfile.ZipFile('FakeNameChanger_v2.1.vpk')
order = [i.filename for i in orig.infolist()]
assert 'eboot.bin' in order and 'index.lua' in order
out = 'FakeNameChanger_v2.1_简体中文_系统输入法修复版.vpk'
zf = zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED)
for name in order:
    if name == 'index.lua':
        data = S.encode('utf-8')
    elif name == 'eboot.bin':
        data = eboot
    else:
        data = orig.read(name)
    zi = zipfile.ZipInfo(name)
    zi.create_system = 3
    zi.external_attr = 0x81a40000
    zi.compress_type = zipfile.ZIP_DEFLATED
    zf.writestr(zi, data)
zi = zipfile.ZipInfo('cjk.ttf')
zi.create_system = 3; zi.external_attr = 0x81a40000; zi.compress_type = zipfile.ZIP_DEFLATED
zf.writestr(zi, ttf)
zf.close()

z = zipfile.ZipFile(out)
print(out, os.path.getsize(out), 'B，MD5', hashlib.md5(open(out, 'rb').read()).hexdigest(),
      'testzip', z.testzip())
print('除 index.lua/eboot.bin 外与原版逐字节一致:',
      all(z.read(n) == orig.read(n) for n in order if n not in ('index.lua', 'eboot.bin')))
print('index.lua 一致:', z.read('index.lua') == S.encode('utf-8'))
print('eboot.bin 一致:', z.read('eboot.bin') == eboot)
print('cjk.ttf 一致:', z.read('cjk.ttf') == ttf)
