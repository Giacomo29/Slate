// DeskPad 2.8 - Freenove FNK0104B / LCDWIKI ES3C28P
// Units: mm. Front glass faces negative Z in assembly.
// Select front, back, switch_test, assembly, fit_test, no_battery_front/back.
// Optional switch geometry (disabled in this version): overall length 23.35 mm, screw pitch 18.30 mm,
// actuator 5.40 x 3.78 mm, swept envelope assumed 9.36 mm, depth incl. pins 16.50 mm.
// Side opposite USB. Confirm envelope and screw fit with switch_test before printing.
// Standard 22.8 mm enclosure without a switch opening.
part = "front";
$fn = 64;
eps = 0.02;
// PCB / geometry per supplied guide and LCDWIKI drawing
pcb_x = 86; pcb_y = 50; clearance = 0.30; wall = 2;
front_t = 1.6; glass_gap = 0.2; glass_z = front_t + glass_gap;
pcb_front = glass_z + 4.3; pcb_back = glass_z + 5.9;
max_parts_z = glass_z + 10.6;
back_t = 2; total_depth = 22.8; compact_depth = 15.2;
// Switch swept envelope 9.36 x 3.78 mm; printed clearance added.
// 2.7 mm screw holes retained from prior case (actual screw diameter unverified).
switch_enabled = false;
switch_y = 22;
switch_pitch = 18.30;
switch_slot_length = 10.0;
switch_slot_height = 4.4;
switch_hole_d = 2.7;
// Center is relative to inner face of back cover. At 22.8 depth, z=17.0.
switch_rear_gap = 3.8;
switch_z = total_depth-back_t-switch_rear_gap;
outer_x = pcb_x + 2*(wall+clearance);
outer_y = pcb_y + 2*(wall+clearance);
off = wall+clearance;
corner_r = 5.8;
// For M3 screws into plastic: tune pilot on a scrap piece first.
screw_d = 3; pilot_d = 2.6; boss_d = 5.5; through_d = 3.3;
// Display window: use false for opening around just the visible area.
full_glass = false;
view_x = 16.69; view_y = 2.9; view_w = 58.65; view_h = 44.2;
glass_x = 8.58; glass_w = 69.2;
holes = [[4,4],[82,4],[4,46],[82,46]];
// USB center referenced to glass surface in the source guide.
usb_y = off + 25; usb_z = glass_z + 7.6;

module rounded2d(w,h,r){
  hull() for(x=[r,w-r],y=[r,h-r]) translate([x,y]) circle(r=r);
}
module rounded_box(w,h,z,r){linear_extrude(height=z) rounded2d(w,h,r);}
module at_holes(){for(p=holes) translate([off+p[0],off+p[1],0]) children();}
module usb_cut(){
  // Local rounded rectangle in Y/Z, extruded along X through USB-side wall.
  translate([-1,usb_y-12.5/2,usb_z-7/2])
    multmatrix([[0,0,1,0],[1,0,0,0],[0,1,0,0],[0,0,0,1]])
      rounded_box(12.5,7,wall+2,3);
}
// Cutting shape in a panel plane (local X = slide direction, local Y = height).
module switch_pattern(thickness=wall+2){
  translate([-switch_slot_length/2,-switch_slot_height/2,-eps])
    cube([switch_slot_length,switch_slot_height,thickness+2*eps]);
  for(x=[-switch_pitch/2,switch_pitch/2])
    translate([x,0,-eps]) cylinder(h=thickness+2*eps,d=switch_hole_d);
}
module switch_cut(depth=total_depth){
  // Right side, away from USB, mounting bosses and the stand's lower side stops.
  translate([outer_x-wall-1,switch_y,depth-back_t-switch_rear_gap])
    multmatrix([[0,0,1,0],[1,0,0,0],[0,1,0,0],[0,0,0,1]])
      switch_pattern();
}
module switch_test(){
  // Print first: same 2 mm mounting wall, with a surrounding handling margin.
  difference(){
    translate([-14,-6.5,0]) rounded_box(28,13,wall,1);
    switch_pattern(wall);
  }
}
module display_cut(){
  if(full_glass){
    // Keep side wall intact: full glass width in X and PCB/glass height in Y.
    translate([off+glass_x-0.25,off-0.25,-eps]) cube([glass_w+0.5,pcb_y+0.5,front_t+2*eps]);
  } else {
    // 45-degree chamfer at the outer surface; narrowest at the glass side.
    chamfer=0.55;
    hull(){
      translate([off+view_x-chamfer,off+view_y-chamfer,-eps]) cube([view_w+2*chamfer,view_h+2*chamfer,eps]);
      translate([off+view_x,off+view_y,chamfer]) cube([view_w,view_h,eps]);
    }
    translate([off+view_x,off+view_y,chamfer-eps]) cube([view_w,view_h,front_t-chamfer+2*eps]);
  }
}
module front_shell(depth=total_depth, test=false){
  h = test ? pcb_front : depth-back_t;
  difference(){
    union(){
      difference(){
        rounded_box(outer_x,outer_y,h,corner_r);
        translate([wall,wall,front_t]) rounded_box(outer_x-2*wall,outer_y-2*wall,h-front_t+eps,corner_r-wall);
      }
      at_holes() translate([0,0,front_t-eps]) cylinder(h=pcb_front-front_t+eps,d=boss_d);
    }
    display_cut();
    usb_cut();
    if(switch_enabled && !test && depth>=20.8) switch_cut(depth);
    // Blind pilot holes: retain the visible face intact.
    at_holes() translate([0,0,front_t+0.45]) cylinder(h=pcb_front-front_t+1,d=pilot_d);
  }
}
module back_assembled(depth=total_depth){
  seam=depth-back_t;
  // Long bosses support the PCB at its mounting holes, without clamping components.
  boss_bottom=pcb_back+0.10;
  difference(){
    union(){
      translate([0,0,seam]) rounded_box(outer_x,outer_y,back_t,corner_r);
      at_holes() translate([0,0,boss_bottom]) cylinder(h=seam-boss_bottom+eps,d=boss_d);
      // Small locating tabs, away from side connectors, USB and battery.
      for(x=[20,outer_x-26],y=[wall+0.25,outer_y-wall-1.25])
        translate([x,y,seam-1]) cube([6,1,1+eps]);
    }
    at_holes() translate([0,0,boss_bottom-eps]) cylinder(h=depth-boss_bottom+2*eps,d=through_d);
    // Recesses for BOOT and RESET: access with nonconductive stylus.
    for(p=[[3.26,36.57],[3.26,13.44]]) translate([off+p[0],off+p[1],seam-eps]) cylinder(h=back_t+2*eps,d=3.4);
    // Rounded vents outside central battery area. Not a dedicated speaker mount.
    for(x=[12,outer_x-15],y=[16,24,32])
      translate([x,y,seam-eps]) rounded_box(3,5,back_t+2*eps,1.4);
  }
}
module back_print(depth=total_depth){
  // Rotate cover so outer face is on print bed, standoffs grow upward.
  translate([0,outer_y,depth]) rotate([180,0,0]) back_assembled(depth);
}
if(part=="front") front_shell();
else if(part=="back") back_print();
else if(part=="switch_test") switch_test();
else if(part=="fit_test") front_shell(test=true);
else if(part=="no_battery_front") front_shell(compact_depth);
else if(part=="no_battery_back") back_print(compact_depth);
else if(part=="assembly") {color("DimGray") front_shell(); color("Silver") back_assembled();}
