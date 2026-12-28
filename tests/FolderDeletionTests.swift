import Foundation
@main struct FolderDeletionTests {
    static func main() {
        let child=SavedLayout(id:"child",name:"Child",profile:Profile(tiles:Profile.blankPage()),category:"folder")
        var parent=SavedLayout(id:"parent",name:"Parent",profile:Profile(tiles:Profile.blankPage()),category:"folder")
        parent.profile.tiles[1]=Tile(label:"Child",kind:"folder",target:child.id,color:0)
        var root=Profile.defaults
        root.tiles[1]=Tile(label:"Parent",kind:"folder",target:parent.id,color:0)
        root.tiles[2]=Tile(label:"Child",kind:"folder",target:child.id,color:0)
        var another=SavedLayout(id:"profile",name:"Profile",profile:root,category:"profile")
        another.profile.tiles[4]=Tile(label:"Parent",kind:"folder",target:parent.id,color:0)
        let library=LayoutLibrary(layouts:[parent,child,another],autoProfiles:true)
        let next=library.removingFolder(parent.id)!
        precondition(next.layouts.count==2 && next.autoProfiles)
        precondition(next.layouts.contains(where:{$0.id==child.id}))
        let other=next.layouts.first(where:{$0.id==another.id})!.profile
        precondition(other.tiles[1].kind=="none" && other.tiles[4].kind=="none")
        precondition(other.tiles[2].target==child.id)
        let main=root.removingFolderLinks(to:parent.id)
        precondition(main.tiles[1].kind=="none" && main.tiles[2]==root.tiles[2])
        precondition(main.tiles[0]==root.tiles[0] && main.pageCount==root.pageCount)
        precondition(library.removingFolder(another.id)==nil)
        precondition(library.removingFolder("missing")==nil)
        precondition(library.layouts.count==3)
    }
}
