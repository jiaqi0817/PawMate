"""Take raw RGBA references from the original, unchanged Metal renderer at native resolution."""
from pathlib import Path
import shutil
import subprocess
import os

root=Path(__file__).resolve().parents[1]
mac=root.parents[1]/'形象优化/爪印伙伴-0.18.0'
dest=root/'.build/gpu'
for directory in ('Assets','mac','cache','tmp'):
    (dest/directory).mkdir(parents=True,exist_ok=True)
for name in ('Pets','Companions'):
    shutil.copyfile(mac/f'Assets/{name}.metal',dest/f'Assets/{name}.metal')
renderer=(mac/'Sources/PetRenderer.swift').read_text()
samples=(mac/'Tests/PartnerRender.swift').read_text().split('private func render(')[0]
runner=r"""
@main private enum RawFrames {
    static func main() throws {
        guard let renderer = PetRenderer.shared else { fatalError("Metal unavailable") }
        for id in 0..<14 {
            let look = PartnerLook(id)
            for s in samples {
                guard let img=renderer.image(side:s.side, pose:s.pose, look:look),
                      let data=img.dataProvider?.data else { fatalError("Render error") }
                precondition(img.bytesPerRow==4*s.side)
                try (data as Data).write(to: URL(fileURLWithPath:"mac/\(id)-\(s.name).rgba"))
            }
        }
    }
}
"""
(dest/'MetalCheck.swift').write_text(renderer+'\n'+samples+'\n'+runner)
subprocess.run(['swiftc','-swift-version','5','-O','-module-cache-path','cache',str(mac/'Sources/Tiger.swift'),'MetalCheck.swift','-o','sampleMetal'],cwd=dest,check=True,env={**os.environ,'TMPDIR':'tmp/'})
subprocess.run(['./sampleMetal'],cwd=dest,check=True)
