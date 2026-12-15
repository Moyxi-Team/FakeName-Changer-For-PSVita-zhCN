# -*- coding: utf-8 -*-
"""按选字器版脚本字符集重生成 cjk.ttf，并按原版元数据打包 VPK。"""
import io, os, re, zipfile, hashlib
from fontTools import subset
from fontTools.ttLib import TTFont

s = io.open('fnc_vpk_picker/index.lua', encoding='utf-8').read()
chars = set(re.findall(r'[^\x00-\x7f]', s))
chars |= set(chr(i) for i in range(0x20, 0x7f))
chars |= set('ⅠⅡⅢ「」：，。、（）／＋－×□△○')
for hi in range(0xb0, 0xf8):
    for lo in range(0xa1, 0xff):
        try:
            chars.add(bytes([hi, lo]).decode('gb2312'))
        except Exception:
            pass
text = ''.join(sorted(chars))
print('字符数', len(text))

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
print('cjk.ttf', len(ttf), 'B，字形', len(cm), '，缺字', miss)
assert not miss, '字库缺字'

# 复核设备真实气泡名
import sqlite3
c = sqlite3.connect('device_app.db')
titles = [r[0] for r in c.execute('SELECT title FROM tbl_appinfo_icon WHERE title IS NOT NULL')]
zh = set(re.findall(r'[^\x00-\x7f]', ' '.join(titles)))
print('设备气泡名非ASCII', len(zh), '字库缺', len([x for x in zh if ord(x) not in cm]))
assert not [x for x in zh if ord(x) not in cm], '气泡名有缺字'

orig = zipfile.ZipFile('FakeNameChanger_v2.1.vpk')
order = [i.filename for i in orig.infolist()]
out = 'FakeNameChanger_v2.1_简体中文_带反馈_带确认.vpk'
zf = zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED)
for name in order:
    data = s.encode('utf-8') if name == 'index.lua' else orig.read(name)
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
print(out, os.path.getsize(out), 'B，MD5', hashlib.md5(open(out, 'rb').read()).hexdigest(), 'testzip', z.testzip())
ok = all(z.read(n) == orig.read(n) for n in order if n != 'index.lua')
print('除 index.lua 外与原版逐字节一致:', ok)
print('index.lua 与源一致:', z.read('index.lua') == s.encode('utf-8'))
print('cjk.ttf 与源一致:', z.read('cjk.ttf') == ttf)
