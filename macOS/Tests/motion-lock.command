#!/bin/zsh
# The gallery can select materials and rigs. The motion implementation and
# the two approved shader files are pinned independently of the settings UI.
set -eu
cd "${0:A:h:h}"
python3 - <<'PY'
from hashlib import sha256
from pathlib import Path

# Pinned at handoff, so the check also works in an extracted source archive.
classic = Path('../爪印伙伴-0.16.0')
study = Path('../新伙伴研究-第一组/Assets/Pets.metal')
checksums = {
    'Sources/FileDrag.swift': '768955f941e96e90c91d9a0f6f8b5ebddf23bd75b291fa86de3dc92cfa6d6ade',
    'Sources/Proof.swift': '950d6490048e873cb4607f498dbd7916a3cad4e233600b280a77f5271ccf04c4',
    'Sources/ScrollRoll.swift': '1aa766eae24d38a5efac2054e69cd695ebd6e28143d495868d0457cd680ca073',
    'Sources/Steering.swift': '82f5f1da443354b5570e7741f22bc056b323793cb66b2a2d0d66d6f21a67a6db',
    'Sources/Stride.swift': '80c1b2f3e43bfff22a136f67cf1f38c31698d409d5699148229c076884dab54b',
    'Sources/Tiger.swift': 'c05bb2493bc9636304ddbc72cd207931a01f6729681ec47b4989464041cd97c1',
    'Sources/main.swift': 'cfaf6ca6c71d7100aed1b2f380464ab3eb747507d1a7f6ffab3ea584941fc26c',
    'Assets/Pets.metal': '73291a79bdb41e8eb0226b111d1909afa26ed73aabacf32e5e9d34c44b963b92',
    'Assets/mew.wav': 'c5c64e0bdfd4a17763fc9a002466796aae1f55d6d5bbfe3713259bc328e7fdf8',
    'Assets/paw.wav': 'cefc2baf61bb7e0cf66d18840ab1b14e7208ac371363515b786b98f43c4227f8',
    'Assets/Companions.metal': '705192bf140edb73ffe3f8a6dd1865defeca3f9ef9b0a5fd5c56e113910a291b',
}
pose_sha = '40715ceed45cb8859cb6a67a990cb2baf40dcb59974601f5c6b04d1e920989f2'

def verify(data, expected, label):
    if sha256(data).hexdigest() != expected:
        raise SystemExit(f'Motion lock failed for {label}')
    print(f'OK  {label}')

for name, expected in checksums.items():
    data = Path(name).read_bytes()
    reference = study if name == 'Assets/Companions.metal' else classic / name
    if reference.is_file() and data != reference.read_bytes():
        raise SystemExit(f'{name} differs from {reference}')
    verify(data, expected, name)

def section(data, start, end):
    if data.count(start) != 1 or data.count(end) != 1 or data.index(start) >= data.index(end):
        raise SystemExit(f'Unexpected source structure at {start!r}')
    return data[data.index(start):data.index(end)]

# The sole change to the pose uniforms is where the selected rig and
# palette come from. Compare every motion field and every buffer index.
renderer = Path('Sources/PetRenderer.swift').read_bytes()
pose = section(renderer, b'        let fold = min(', b'        let width = pipeline.threadExecutionWidth')
new_style = b'look.dogRig ? 1 : 0, Float(look.tone)'
old_style = b'isDog ? 1 : 0, Float(tigerTone)'
if pose.count(new_style) != 1:
    raise SystemExit('Expected the two appearance selectors in the pose buffer')
verify(pose.replace(new_style,old_style), pose_sha, '0.16.0 pose fields and Metal buffer layout')

pets = Path('Assets/Pets.metal').read_bytes()
companions = Path('Assets/Companions.metal').read_bytes()
def rig(data):
    return section(data, b'Pet rig(', b'float3 headSpace(')

if rig(pets) != rig(companions):
    raise SystemExit('The companion and classic Pet rig functions differ')
print('OK  Pet rig() identical across classic and gallery models')

# The extra assignment only selects appearance. Preserve the camera,
# sleep symbols, shadow, double-pounce contact and projection code.
anchor = b'float segmentDistance('
selector = b'    a.kind=int(ctl.style.y);\n'
if (pets.count(anchor) != 1 or companions.count(anchor) != 1
    or companions.count(selector) != 1
    or pets.split(anchor)[1] != companions.split(anchor)[1].replace(selector,b'')):
    raise SystemExit('Unexpected change to projection or contact effects')
print('OK  Projection, sleep and pounce effects identical')
PY
