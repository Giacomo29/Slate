import bpy, math, sys
from pathlib import Path
from mathutils import Vector
out=Path(sys.argv[sys.argv.index('--')+1])

def reset():
    bpy.ops.object.select_all(action='SELECT'); bpy.ops.object.delete(use_global=False)
    for m in list(bpy.data.materials): bpy.data.materials.remove(m)

def mat(name,color,metal=0,rough=.35):
    m=bpy.data.materials.new(name);m.diffuse_color=(*color,1);m.use_nodes=True
    p=m.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*color,1)
    p.inputs['Metallic'].default_value=metal;p.inputs['Roughness'].default_value=rough
    return m

def cube(name,loc,dimensions,material,bevel=.15):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    ob=bpy.context.object;ob.name=name;ob.dimensions=dimensions
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    ob.data.materials.append(material)
    if bevel:
        b=ob.modifiers.new('Soft manufactured edges','BEVEL');b.width=bevel;b.segments=4
        b.affect='EDGES'
        n=ob.modifiers.new('Weighted normals','WEIGHTED_NORMAL')
    return ob

def hole(obj,loc,r):
    bpy.ops.mesh.primitive_cylinder_add(vertices=64,radius=r,depth=4,location=loc)
    cutter=bpy.context.object
    bpy.context.view_layer.objects.active=obj
    b=obj.modifiers.new('Mounting hole','BOOLEAN');b.operation='DIFFERENCE';b.object=cutter
    bpy.ops.object.modifier_apply(modifier=b.name);bpy.data.objects.remove(cutter,do_unlink=True)

def wire(name,pts,r,m):
    cv=bpy.data.curves.new(name,'CURVE');cv.dimensions='3D';cv.resolution_u=32;cv.bevel_depth=r;cv.bevel_resolution=5
    sp=cv.splines.new('BEZIER');sp.bezier_points.add(len(pts)-1)
    for bp,p in zip(sp.bezier_points,pts):bp.co=p;bp.handle_left_type='AUTO';bp.handle_right_type='AUTO'
    ob=bpy.data.objects.new(name,cv);bpy.context.collection.objects.link(ob);cv.materials.append(m)

def point_at(o,target): o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
def area(name,loc,target,energy,size,color):
    bpy.ops.object.light_add(type='AREA',location=loc);l=bpy.context.object;l.name=name;l.data.energy=energy*12;l.data.shape='DISK';l.data.size=size;l.data.color=color;point_at(l,target)

def setup(target,camera,scale,floor_z,unit):
    scene=bpy.context.scene
    bg=mat('Graphite blue studio floor',(.027,.043,.063),.08,.56)
    cube('Studio surface',(0,0,floor_z-.25),(unit*12,unit*12,.5),bg,0)
    bpy.ops.object.camera_add(location=camera);cam=bpy.context.object;point_at(cam,target)
    cam.data.type='ORTHO';cam.data.ortho_scale=scale;cam.data.clip_end=unit*50;scene.camera=cam
    # scale light power with scene size to keep consistent exposure.
    u=unit/30.;cx,cy,cz=target
    area('Softbox key',(cx-32*u,cy-40*u,cz+55*u),target,2400*u*u,38*u,(.94,.97,1))
    area('Softbox fill',(cx+42*u,cy-14*u,cz+28*u),target,1250*u*u,38*u,(.75,.85,1))
    area('Warm rim',(cx+12*u,cy+38*u,cz+38*u),target,2100*u*u,30*u,(1,.91,.76))
    scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.15,.20,.27,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.35
    scene.render.engine='CYCLES';scene.cycles.samples=64;scene.cycles.use_denoising=False
    scene.render.resolution_x=1000;scene.render.resolution_y=620;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='JPEG';scene.render.image_settings.quality=91
    scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast'
    scene.render.film_transparent=False

def switch():
    reset()
    plastic=mat('Black thermoplastic',(.032,.035,.041),.08,.34)
    lever=mat('Textured black actuator',(.055,.058,.068),.05,.48)
    steel=mat('Dark stamped steel',(.21,.23,.26),.8,.29)
    tin=mat('Tinned contact metal',(.62,.61,.57),.88,.24)
    body=cube('Switch body (illustrative)',(0,0,3.8),(15.2,7.15,6.6),plastic,.38)
    # A thin dark stamped mounting flange lies above the body.
    flange=cube('Mounting flange', (0,0,7.25),(23.35,7.0,.8),steel,.22)
    for x in (-9.15,9.15):hole(flange,(x,0,7.25),1.25)
    cube('Recessed slide insert',(0,0,7.75),(10.1,4.2,.36),plastic,.16)
    cube('Actuator',(-1.6,0,9.25),(5.4,3.78,2.95),lever,.25)
    for i in range(5):cube('Grip rib',(-3.65+i*1.03,0,10.77),(.35,3.28,.34),lever,.11)
    # Visible leads are illustrative, not a physical pinout.
    for x in (-3.4,0,3.4):
        cube('Contact lug (illustrative)',(x,-2.9,.05),(1.0,1.0,2.2),tin,.08)
    setup((0,0,5), (30,-42,33),31,-1.2,30)
    bpy.context.scene.render.filepath=str(out/'slate-slide-switch.jpg');bpy.ops.render.render(write_still=True)

def battery():
    reset()
    foil=mat('Satin aluminium polymer pouch',(.64,.68,.73),.52,.38)
    seal=mat('Pouch edge seal',(.46,.51,.56),.48,.5)
    kapton=mat('Amber insulating tape',(.48,.25,.045),.1,.38)
    wrap=mat('Black insulated terminal area',(.028,.03,.032),.05,.47)
    red=mat('Red insulated lead',(.56,.034,.048),0,.4)
    black=mat('Black insulated lead',(.014,.019,.027),0,.44)
    connector=mat('Off-white connector shell',(.81,.8,.71),.05,.3)
    # Nominal 403450 cell envelope, without promising any specific maker or capacity.
    cube('Edge seal',(0,0,.65),(34,50,1.0),seal,.46)
    cube('Foil pouch',(0,-.8,2.15),(33.2,47.5,3.5),foil,1.3)
    cube('Terminal insulation',(0,23.2,2.15),(32.4,3.7,3.4),kapton,.52)
    cube('Protection circuit cover',(0,24.3,1.8),(15.5,4.6,2.1),wrap,.36)
    wire('Positive lead illustration',[(-3.4,26,2),(-2.2,30,2.4),(4.5,34,2),(11,34.9,1.4),(15,32,1.4)],.66,red)
    wire('Negative lead illustration',[(3.4,26,2),(5,30,1.95),(9.5,31.9,1.7),(13.2,30.9,1.4),(15,29.3,1.4)],.66,black)
    plug=cube('Generic two-contact shell',(17.6,30.65,1.65),(6.1,4.9,3.3),connector,.4)
    cube('Latch',(17.2,30.65,3.25),(3.8,3.7,.6),connector,.14)
    # No pin numbers: the rendered plug is a generic mechanical illustration.
    setup((0,3,1.5), (73,-88,94),90,-.02,65)
    bpy.context.scene.render.filepath=str(out/'slate-optional-battery.jpg');bpy.ops.render.render(write_still=True)

switch();battery()
