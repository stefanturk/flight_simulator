import bpy, json, math
from mathutils import Vector, Quaternion
from bpy_extras.object_utils import world_to_camera_view as wcv
bpy.ops.wm.read_factory_settings(use_empty=True)
import os; HERE=os.path.dirname(os.path.abspath(__file__))
bpy.ops.import_scene.gltf(filepath=HERE+'/../../assets/ship/ship.glb')
sc=bpy.context.scene
for o in list(sc.objects):
    if o.name.startswith('Gear') or o.name=='Probe': o.hide_render=True
def setm(n,c,m=None,r=None,e=0):
    b=bpy.data.materials[n].node_tree.nodes['Principled BSDF']
    for l in list(bpy.data.materials[n].node_tree.links):
        if l.to_socket==b.inputs['Base Color']: bpy.data.materials[n].node_tree.links.remove(l)
    b.inputs['Base Color'].default_value=(*c,1)
    if m is not None:b.inputs['Metallic'].default_value=m
    if r is not None:b.inputs['Roughness'].default_value=r
    b.inputs['Emission Color'].default_value=(*c,1); b.inputs['Emission Strength'].default_value=e
setm('Hull',(.72,.75,.8),.3,.33); setm('Accent',(1,.16,.02),.1,.35,.25); setm('Glass',(.01,.03,.06),.7,.06)
setm('Glow',(.35,.75,1),0,.5,14); setm('LampR',(1,.02,.01),0,.3,6); setm('LampG',(.02,1,.3),0,.3,6)
sc.render.engine='CYCLES'; sc.cycles.samples=40; sc.cycles.use_denoising=True
try:
    p=bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type='METAL'; p.get_devices()
    for d in p.devices: d.use=True
    sc.cycles.device='GPU'
except Exception as e: print('cpu',e)
sc.render.film_transparent=True; sc.render.resolution_x=sc.render.resolution_y=1024
sc.view_settings.view_transform='Standard'
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; bg=w.node_tree.nodes.get('Background') or w.node_tree.nodes[0]
cd=bpy.data.cameras.new('c'); cam=bpy.data.objects.new('c',cd); sc.collection.objects.link(cam); sc.camera=cam
# name: camera direction, image roll, lens, distance, world colour, suns (direction light comes from, colour, power)
P={
'planet':((-.5,-1,.95),52,70,31,(.03,.05,.11),[((.9,.5,.35),(1,.7,.42),2.6),((-1,-.2,.5),(.3,.55,1),1.7),((0,-.4,1),(.8,.9,1),.45)]),
'sunset':((-.35,-1,-.5),62,65,31,(.05,.02,.07),[((.9,.6,.5),(1,.4,.15),4),((-.9,.5,.3),(1,.15,.45),3.5),((0,-1,-.5),(.4,.2,.8),.35)]),
'emblem':((0,-.12,1),45,85,42,(.2,.25,.34),[((-.8,.5,.8),(1,.97,.9),1.9),((1,-.5,.3),(.3,.6,1),1.0)]),
'fire':((.62,1,.34),-24,55,24,(.02,.02,.045),[((-1,-.5,.45),(1,.36,.06),5),((.2,-1,.8),(1,.5,.15),2.6),((.9,.6,.7),(.5,.68,1),1.0)]),
}
pts={}
for n,(d,roll,lens,dist,wc,suns) in P.items():
    for o in [o for o in sc.objects if o.type=='LIGHT']: bpy.data.objects.remove(o)
    for v,c,s in suns:
        l=bpy.data.lights.new('s','SUN'); l.energy=s; l.color=c; l.angle=.05
        o=bpy.data.objects.new('s',l); sc.collection.objects.link(o); o.rotation_mode='QUATERNION'; o.rotation_quaternion=Vector(v).to_track_quat('Z','Y')
    bg.inputs[0].default_value=(*wc,1); bg.inputs[1].default_value=1
    d=Vector(d).normalized(); t=Vector((0,.3,.2))
    cam.location=t+d*dist; cam.rotation_mode='QUATERNION'
    cd.lens=lens
    q=d.to_track_quat('Z','Y'); cam.rotation_quaternion=q; bpy.context.view_layer.update()
    A=wcv(sc,cam,Vector((0,7.5,0))); B=wcv(sc,cam,Vector((0,-6,0)))
    now=math.degrees(math.atan2(A.y-B.y,A.x-B.x)); cam.rotation_quaternion=q@Quaternion((0,0,1),math.radians(now-roll))
    bpy.context.view_layer.update()
    pts[n]={k:[*wcv(sc,cam,Vector(v))][:2] for k,v in dict(L=(-1.42,-6.5,.02),R=(1.42,-6.5,.02),L2=(-1.42,-14,.02),R2=(1.42,-14,.02)).items()}
    sc.render.filepath=f'{__file__.rsplit("/",1)[0]}/ship_{n}.png'; bpy.ops.render.render(write_still=True)
json.dump(pts,open(__file__.rsplit('/',1)[0]+'/pts.json','w'))
