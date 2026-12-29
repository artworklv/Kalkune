import bpy,struct,json,math
from mathutils import Vector
W='/home/centaurea/.cache/k16-icons/'
def strip(f):
    b=open(W+f+'.glb','rb').read();n=struct.unpack('<I',b[12:16])[0];d=json.loads(b[20:20+n]);rest=b[20+n:]
    for m in d['materials']:
        for k in('normalTexture','occlusionTexture','emissiveTexture'):m.pop(k,None)
        for k in('baseColorTexture','metallicRoughnessTexture'):m['pbrMetallicRoughness'].pop(k,None)
    for k in('images','textures','samplers'):d.pop(k,None)
    for k in('extensionsRequired','extensionsUsed'):d[k]=[x for x in d.get(k,[]) if x=='KHR_mesh_quantization']
    j=json.dumps(d).encode();j+=b' '*(-len(j)%4)
    open(W+f+'_s.glb','wb').write(b'glTF'+struct.pack('<III',2,20+len(j)+len(rest),len(j))+b'JSON'+j+rest)
strip('gear');strip('c4')
def mat(o,c,rough=.6,metal=0):
    m=bpy.data.materials.new('x');m.use_nodes=True;p=next(n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    p.inputs['Base Color'].default_value=(*c,1);p.inputs['Roughness'].default_value=rough;p.inputs['Metallic'].default_value=metal
    o.data.materials.clear();o.data.materials.append(m)
for out,f,root in(('gr0','gear','gr_f1'),('gr1','gear','gr_rgd5'),('c4','c4','c4')):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=W+f+'_s.glb')
    keep=[o for o in bpy.data.objects if o.type=='MESH' and (o.name.startswith(root) and 'deton' not in o.name)]
    if not keep: keep=[o for o in bpy.data.objects if o.type=='MESH' and o.parent and o.parent.name==root]
    for o in list(bpy.data.objects):
        if o.type=='MESH' and o not in keep:o.hide_render=True
    print(out,[(o.name,tuple(round(x,3) for x in o.dimensions)) for o in keep])
    for o in keep:
        o.hide_render=False
        if f=='gear':mat(o,(.10,.15,.05) if 'body' in o.name else (.45,.42,.36),.6 if 'body' in o.name else .4)
        else:
            bpy.context.view_layer.objects.active=o;o.select_set(True);bpy.ops.object.mode_set(mode='EDIT');bpy.ops.mesh.select_all(action='SELECT');bpy.ops.mesh.remove_doubles(threshold=.00002);bpy.ops.mesh.separate(type='LOOSE');bpy.ops.object.mode_set(mode='OBJECT')
            ps=[q for q in bpy.data.objects if q.type=='MESH' and (q==o or q.name.startswith('c4.'))];keep=ps
            for q in ps:
                a=sorted(q.dimensions);mat(q,(.24,.25,.11) if a[2]>.2 and a[1]>.09 else (.04,.045,.05) if a[1]>.03 else (.5,.03,.02));print('part',a)
    ps=[o.matrix_world@Vector(c) for o in keep for c in o.bound_box];lo=Vector(map(min,zip(*ps)));hi=Vector(map(max,zip(*ps)));mid=(lo+hi)/2;s=(hi-lo).length
    sc=bpy.context.scene;cam=bpy.data.objects.new('c',bpy.data.cameras.new('c'));sc.collection.objects.link(cam);sc.camera=cam
    d=Vector((1,-.45,.2)) if f=='gear' else Vector((.5,-.7,.9));cam.location=mid+d.normalized()*s*3;cam.rotation_euler=(-d).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=s*1.05;cam.data.clip_start=.001
    for c,e,v in(((1,.62,.35),6,(1,-.5,.7)),((.35,.5,1),2.5,(-1,-.6,.2))):
        l=bpy.data.objects.new('l',bpy.data.lights.new('l','SUN'));sc.collection.objects.link(l);l.data.energy=e;l.data.color=c;l.rotation_euler=(-Vector(v)).to_track_quat('-Z','Y').to_euler()
    sc.render.engine='CYCLES';sc.cycles.samples=32;sc.cycles.device='CPU';sc.render.film_transparent=True;sc.render.resolution_x=sc.render.resolution_y=480;sc.view_settings.view_transform='Standard';sc.render.filepath=W+f'own_{out}.png';bpy.ops.render.render(write_still=True)
