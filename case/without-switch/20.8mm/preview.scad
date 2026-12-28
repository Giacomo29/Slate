use <DeskPad_28.scad>
use <DeskPad_supporto.scad>
color("#33383d") stand();
case_pose(){
 color("#22262b") front_shell();
 color("#424950") back_assembled();
 color("#172638") translate([18.99,5.2,1.81]) cube([58.65,44.2,0.6]);
 for (i=[0:2],j=[0:1]) color(j==0?"#3983a8":"#416a60") translate([22+i*18,9+j*20,1.79]) cube([15,16,.02]);
}
