"""Adapt the CC0 Kenney Space Kit multipart astronauts to the Mini Characters rig.
No external dependencies. Run after import_assets.py, or call build(root).
The six original mesh parts have rigid single-bone weights; all 32 animations
and their original skeleton are retained. Original assets are not overwritten.
"""
import json, struct, math
from pathlib import Path


def load(path):
    raw = path.read_bytes()
    assert raw[:4] == b'glTF'
    n = struct.unpack_from('<I', raw, 12)[0]
    return json.loads(raw[20:20+n]), raw[28+n:]


def read(j, b, i):
    a = j['accessors'][i]; v = j['bufferViews'][a['bufferView']]
    n = {'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
    fmt = {5121:'B',5123:'H',5125:'I',5126:'f'}[a['componentType']]
    st = struct.Struct('<'+fmt*n)
    off = v.get('byteOffset',0)+a.get('byteOffset',0)
    return [st.unpack_from(b,off+k*v.get('byteStride',st.size)) for k in range(a['count'])]


def build_one(root, version):
    j, b = load(root/'assets/human/character-male-a.glb')
    a, src = load(root/f'assets/space/astronaut{version}.glb')
    blob=bytearray(b[:j['buffers'][0]['byteLength']]);
    def add(values, fmt, typ, comp, target=None, bounds=False):
        while len(blob)%4: blob.append(0)
        start=len(blob); st=struct.Struct('<'+fmt)
        for row in values: blob.extend(st.pack(*row))
        view={'buffer':0,'byteOffset':start,'byteLength':len(blob)-start}
        if target: view['target']=target
        j['bufferViews'].append(view)
        acc={'bufferView':len(j['bufferViews'])-1,'componentType':comp,'count':len(values),'type':typ}
        if bounds:
            acc['min']=[min(row[i] for row in values) for i in range(len(values[0]))]
            acc['max']=[max(row[i] for row in values) for i in range(len(values[0]))]
        j['accessors'].append(acc);return len(j['accessors'])-1
    # Source astronaut front is -Z, character front is +Z. Mirror the source
    # X and Z together (a proper 180-degree rotation), not triangle winding.
    # Align every rigid part to the matching human skeleton rest pivot.
    pivots={}
    def visit(i,p):
        node=j['nodes'][i]; t=node.get('translation',[0,0,0]); q=tuple(p[k]+t[k] for k in range(3));pivots[i]=q
        for child in node.get('children',[]):
            if child<8: visit(child,q)
    visit(0,(0,0,0))
    mats=len(j['materials'])
    for material in a['materials']:
        material['pbrMetallicRoughness']['metallicFactor']=0.12
        material['pbrMetallicRoughness']['roughnessFactor']=0.65
        j['materials'].append(material)
    # The original B helmet uses a dark face material. Make A's visor dark blue
    # instead of the original exposed skin color, keeping all geometry intact.
    j['materials'][mats+4]['pbrMetallicRoughness']['baseColorFactor']=[0.055,0.19,0.25,1]
    mapping={'armLeft':5,'armRight':6,'body':4,'head':7,'legLeft':2,'legRight':3}
    primitives=[]
    for node in a['nodes']:
        if node.get('name') not in mapping:continue
        name=node['name']; bone=mapping[name]; px,py,pz=pivots[bone]
        for prim in a['meshes'][node['mesh']]['primitives']:
            pos=read(a,src,prim['attributes']['POSITION']); normal=read(a,src,prim['attributes']['NORMAL']);
            scale=node['scale']; arm=name.startswith('arm'); leg=name.startswith('leg'); head=name=='head'
            sign=1 if bone in (2,5) else -1
            # Center limb meshes around the shoulder/hip; align feet to y=0.
            cx=(min(v[0] for v in pos)+max(v[0] for v in pos))/2
            if arm:
                angle=sign*math.pi/4; sx=0.69; sy=0.69; sz=0.82
            elif leg:
                angle=0; sx=0.85; sy=py/(-min(v[1] for v in pos)*scale[1]); sz=0.90
            elif head:
                angle=0; sx=1.0; sy=0.98; sz=1.0
            else:
                angle=0; sx=0.88; sy=0.72; sz=0.85
            co,si=math.cos(angle),math.sin(angle)
            def transform(v, n=False):
                x,y,z=v
                if n:
                    x,y,z=-x/(scale[0]*sx),y/(scale[1]*sy),-z/(scale[2]*sz)
                else:
                    x=-(x-cx if arm or leg else x)*scale[0]*sx;y*=scale[1]*sy;z*=-scale[2]*sz
                x,y=x*co-y*si,x*si+y*co
                if n:
                    l=math.sqrt(x*x+y*y+z*z);return (x/l,y/l,z/l)
                return (x+px,y+py,z+pz)
            pp=[transform(v) for v in pos]; nn=[transform(v,True) for v in normal]
            attrs={'POSITION':add(pp,'fff','VEC3',5126,34962,True),'NORMAL':add(nn,'fff','VEC3',5126,34962),'JOINTS_0':add([(bone-1,0,0,0)]*len(pp),'BBBB','VEC4',5121,34962),'WEIGHTS_0':add([(1.,0.,0.,0.)]*len(pp),'ffff','VEC4',5126,34962)}
            idx=read(a,src,prim['indices'])
            primitives.append({'attributes':attrs,'indices':add(idx,'I','SCALAR',5125,34963),'material':mats+prim['material'],'mode':4})
    j['meshes']=[{'name':'EVA suit','primitives':primitives}]
    j['nodes'][0]['children']=[1,8]; j['nodes'][0]['name']='EVA-'+version
    j['nodes'][8].update(mesh=0,skin=0,name='suit-mesh');j['nodes']=j['nodes'][:9];j['skins']=j['skins'][:1]
    j['scenes'][0]['name']='EVA-'+version
    j['buffers'][0]['byteLength']=len(blob)
    while len(blob)%4:blob.append(0)
    js=json.dumps(j,separators=(',',':')).encode();js+=b' '*((-len(js))%4)
    result=struct.pack('<4sII',b'glTF',2,12+8+len(js)+8+len(blob))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(blob),b'BIN\0')+blob
    (root/f'assets/human/eva-{version}.glb').write_bytes(result)
    print(f'EVA-{version}: {len(primitives)} surfaces, {len(j["animations"])} animations')


def build(root):
    for version in 'AB': build_one(root,version)

if __name__=='__main__': build(Path(__file__).resolve().parent)
