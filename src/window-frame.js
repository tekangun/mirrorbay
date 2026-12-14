ObjC.import('CoreGraphics');
function run(argv){
  var pid = parseInt(argv[0]);
  var list = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo($.kCGWindowListOptionOnScreenOnly | $.kCGWindowListExcludeDesktopElements, 0)));
  for (var w of list){ if (w.kCGWindowOwnerPID==pid && w.kCGWindowLayer==0){ var b=w.kCGWindowBounds; return [Math.round(b.X),Math.round(b.Y),Math.round(b.Width),Math.round(b.Height)].join(' ');} }
  return '';
}
