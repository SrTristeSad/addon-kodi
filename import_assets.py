"""Copy the exact CC0 assets used by this prototype from the three original ZIPs.
Run: python import_assets.py path/to/your/downloads
"""
from pathlib import Path
from zipfile import ZipFile
import sys
ROOT = Path(__file__).resolve().parent
PACKS = {
    'human': ['character-female-a.glb','character-female-b.glb','character-female-c.glb','character-male-a.glb','character-male-b.glb','character-male-c.glb','character-robot.glb','character-female-d.glb','character-female-e.glb','character-female-f.glb','character-male-d.glb','character-male-e.glb','character-male-f.glb','character-male-g.glb'],
    'space': ['hangar_roundA.glb','hangar_roundGlass.glb','machine_generator.glb','machine_barrelLarge.glb','machine_wireless.glb','rock_crystals.glb','rock_largeA.glb','craft_cargoA.glb','rover.glb','corridor_cross.glb','platform_large.glb','turret_single.glb','astronautA.glb','astronautB.glb','hangar_largeA.glb','hangar_smallA.glb','hangar_smallB.glb','hangar_roundB.glb','machine_generatorLarge.glb','machine_wirelessCable.glb','satelliteDish_large.glb','crater.glb','craterLarge.glb','rock_crystalsLargeA.glb','rock_largeB.glb','desk_computer.glb','desk_chair.glb'],
    'alien': ['House_Single.gltf','SolarPanel_Ground.gltf','GeodesicDome.gltf','Rock_1.gltf','Rock_3.gltf','Tree_Spiral_1.gltf','Enemy_ExtraSmall.gltf','Enemy_Large.gltf','Plant_1.gltf','Plant_2.gltf','Pickup_Crate.gltf','Rover_1.gltf','House_Long.gltf','House_Cylinder.gltf','Building_L.gltf','Rock_2.gltf','Rock_4.gltf','Tree_Lava_1.gltf','Tree_Blob_1.gltf','Tree_Spikes_1.gltf','Bush_1.gltf','Grass_2.gltf'],
}
def kind(name):
    name = name.lower()
    if 'mini-characters' in name: return 'human'
    if 'ultimate space kit' in name: return 'alien'
    if 'space-kit' in name: return 'space'
    return None

def extract(directory):
    seen = set()
    for archive in sorted(Path(directory).glob('*.zip')):
        group = kind(archive.name)
        if not group or group in seen: continue
        target = ROOT / 'assets' / group
        target.mkdir(parents=True, exist_ok=True)
        with ZipFile(archive) as z:
            members = z.namelist()
            for basename in PACKS[group]:
                options = [n for n in members if n.endswith('/'+basename) and ('/GLB format/' in n or '/GLTF format/' in n or '/GLTF/' in n)]
                if len(options) != 1: raise ValueError(f'{archive.name}: {basename} -> {options}')
                (target / basename).write_bytes(z.read(options[0]))
            if group == 'human':
                texture = next(n for n in members if n.endswith('/GLB format/Textures/colormap.png'))
                (target / 'Textures').mkdir(exist_ok=True)
                (target / 'Textures' / 'colormap.png').write_bytes(z.read(texture))
            license_file = next(n for n in members if n.lower().endswith('license.txt'))
            (target / 'LICENSE.txt').write_bytes(z.read(license_file))
        seen.add(group)
        print(f'{group}: {len(PACKS[group])} modelos importados')
    if seen != set(PACKS): raise SystemExit('Pacotes ausentes: '+', '.join(set(PACKS)-seen))
    from build_eva import build
    build(ROOT)
if __name__ == '__main__':
    extract(sys.argv[1] if len(sys.argv)>1 else ROOT)
