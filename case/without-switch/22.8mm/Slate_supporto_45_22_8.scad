// DeskPad 2.8 - removable Stream Deck style desktop cradle
// millimeters; change angle between 35 and 55 degrees. Print base down.
part="stand";
angle=45;
case_w=90.6; case_h=54.6; case_d=22.8;
clearance=0.35; side=2.6; width=case_w+2*(side+clearance);
base_h=13; rear_extra=9; toe=17; air_gap=2.2;
$fn=40;
c=cos(angle); s=sin(angle);
// case local y=0 is top, z=0 is display front. Rear lower edge at y=0, z=base_h in desk coordinates.
module case_pose(){translate([0,case_h*c-case_d*s,base_h+case_h*s+case_d*c]) rotate([angle-180,0,0]) children();}
module prism_x(poly,w){multmatrix([[0,0,1,0],[1,0,0,0],[0,1,0,0],[0,0,0,1]]) linear_extrude(height=w) polygon(poly);}
module wedge(){
  // Main body is a continuous printable wedge; rails lift case above it for airflow.
  translate([-side-clearance,0,0]) prism_x([[-toe,0],[case_h*c+rear_extra,0],[case_h*c,base_h+case_h*s-air_gap/c],[0,base_h-air_gap/c],[-toe,3]],width);
}
module rails(){
  case_pose(){
    // Contact rails give the rear panel 2.2 mm of ventilation clearance.
    for(x=[0.6,case_w-4.1]) translate([x,0.3,case_d-0.01]) cube([3.5,case_h-0.6,air_gap+1.4]);
    // Lower stop: broad lip touches only the rear portion of the case edge.
    translate([5,case_h+clearance,case_d-7]) cube([case_w-10,2.7,14]);
    translate([5.1,case_h-3,case_d+0.35]) cube([case_w-10.2,6,6.6]);
    // Side stops with a small sliding clearance, not across the USB opening.
    for(x=[-side-clearance+0.1,case_w+clearance]) translate([x,case_h-17,case_d-4.8]) cube([side-0.1,15,12]);
  }
}
module stand(){union(){wedge();rails();}}
if(part=="stand") stand();
else if(part=="assembly") {color("#30343a") stand(); color("#454950") case_pose() cube([case_w,case_h,case_d]);}
