"""Inspect all embedded iPhone Mach-O binaries before packaging."""
import pathlib, struct, plistlib, sys
app = pathlib.Path(sys.argv[1])
def require(condition, message):
    if not condition:
        raise SystemExit(message)
def meta(p):
    return plistlib.loads(p.read_bytes())
main = meta(app / 'Info.plist')
require(main['CFBundleIdentifier'] == 'com.openminis.app', 'Unexpected app ID')
require(main['CFBundleShortVersionString'] == '1.16', 'Unexpected app version')
require(main['MinimumOSVersion'] == '15.4', 'Wrong target')
require((app / 'PlugIns/MinisShare.appex/MinisShare').is_file(), 'Missing share extension')
seen = set()
for p in app.rglob('*'):
    if not p.is_file():
        continue
    if p.name == 'Info.plist':
        ver = meta(p).get('MinimumOSVersion', '0.0')
        require(tuple(map(int, ver.split('.')[:2])) <= (15, 4), str(p) + ' ' + ver)
    with p.open('rb') as f:
        header = f.read(32)
        require(header[:4] not in (b'\xca\xfe\xba\xbe', b'\xca\xfe\xba\xbf'), 'Check universal file ' + str(p))
        if header[:4] != b'\xcf\xfa\xed\xfe':
            continue
        cpu, subtype, kind, count, size = struct.unpack_from('<5I', header, 4)
        require(cpu == 0x100000c, 'Wrong arch ' + str(p))
        data = f.read(size)
    pos = 0
    target = None
    for _ in range(count):
        cmd, length = struct.unpack_from('<II', data, pos)
        if cmd == 50:
            platform, target = struct.unpack_from('<II', data, pos+8)
            require(platform == 2, 'Not iOS ' + str(p))
        if cmd == 37:
            target = struct.unpack_from('<I', data, pos+8)[0]
        if cmd in (12, 0x8000001f):
            name = data[pos+24:pos+length].split(b'\0')[0].decode().split('/')[-1]
            require(name not in {'AppIntents','ActivityKit','Charts','WeatherKit','CoreTransferable','_PhotosUI_SwiftUI'}, str(p)+' requires '+name)
        pos += length
    require(target and target <= 0x0f0400, 'Incompatible deployment target ' + str(p))
    print(p.name, target >> 16, (target >> 8) & 255)
    seen.add(p.name)
require({'Minis','MinisShare','RealTimeCutVADCXXLibrary'} <= seen, 'Missing main, share or voice binary')
