// Save or restore the whole general pasteboard (every item, every type: text, images, files).
// Usage: osascript -l JavaScript Tests/clipboard.js save|restore <dir>
ObjC.import('AppKit');
function run(argv) {
  const [mode, dir] = argv;
  const pb = $.NSPasteboard.generalPasteboard;
  const fm = $.NSFileManager.defaultManager;
  if (mode === 'save') {
    fm.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(dir, true, $(), null);
    const items = pb.pasteboardItems ? ObjC.unwrap(pb.pasteboardItems) : [];
    const manifest = [];
    items.forEach((item, i) => {
      ObjC.unwrap(item.types).forEach((t, j) => {
        const type = ObjC.unwrap(t);
        const data = item.dataForType(type);
        if (data.isNil()) return;
        const file = `${dir}/${i}-${j}.bin`;
        data.writeToFileAtomically(file, true);
        manifest.push({ item: i, type, file });
      });
    });
    $(JSON.stringify(manifest)).writeToFileAtomicallyEncodingError(`${dir}/manifest.json`, true, $.NSUTF8StringEncoding, null);
    return `saved ${manifest.length} type(s)`;
  }
  const manifest = JSON.parse(ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError(`${dir}/manifest.json`, $.NSUTF8StringEncoding, null)));
  pb.clearContents;
  const byItem = {};
  manifest.forEach(m => { (byItem[m.item] = byItem[m.item] || []).push(m); });
  const items = Object.keys(byItem).map(k => {
    const it = $.NSPasteboardItem.alloc.init;
    byItem[k].forEach(m => it.setDataForType($.NSData.dataWithContentsOfFile(m.file), m.type));
    return it;
  });
  if (items.length) pb.writeObjects($(items));
  return `restored ${manifest.length} type(s)`;
}
