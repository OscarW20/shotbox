// Save or restore the whole general pasteboard (every item, every type: text, images, files).
// Usage: osascript -l JavaScript Tests/clipboard.js save|restore <dir>
// Every step is checked; any failure throws, so osascript exits non-zero.
//  - save never touches the clipboard; a failed save leaves no manifest, so it can't be "restored".
//  - restore loads and checks the whole backup before clearing the clipboard, then verifies the
//    clipboard afterwards. It never deletes the backup.
ObjC.import('AppKit');
function fail(msg) { throw new Error(msg); }
function run(argv) {
  const [mode, dir] = argv;
  if (!dir || (mode !== 'save' && mode !== 'restore')) fail('usage: save|restore <dir>');
  const pb = $.NSPasteboard.generalPasteboard;
  const fm = $.NSFileManager.defaultManager;
  const manifestPath = `${dir}/manifest.json`;

  if (mode === 'save') {
    if (!fm.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(dir, true, $(), null))
      fail(`can't create ${dir}`);
    const items = pb.pasteboardItems.isNil() ? [] : ObjC.unwrap(pb.pasteboardItems);
    const manifest = [];
    items.forEach((item, i) => {
      ObjC.unwrap(item.types).forEach((t, j) => {
        const type = ObjC.unwrap(t);
        const data = item.dataForType(type);
        if (data.isNil()) return;            // promised type with no data: nothing to keep
        const file = `${dir}/${i}-${j}.bin`;
        if (!data.writeToFileAtomically(file, true)) fail(`can't write ${file}`);
        manifest.push({ item: i, type, file, length: Number(data.length) });
      });
    });
    // Manifest last: it only exists if every data file was written.
    if (!$(JSON.stringify(manifest)).writeToFileAtomicallyEncodingError(manifestPath, true, $.NSUTF8StringEncoding, null))
      fail(`can't write ${manifestPath}`);
    return `saved ${manifest.length} type(s)`;
  }

  const text = $.NSString.stringWithContentsOfFileEncodingError(manifestPath, $.NSUTF8StringEncoding, null);
  if (text.isNil()) fail(`no backup at ${manifestPath}`);
  const manifest = JSON.parse(ObjC.unwrap(text));
  // Load everything first; bail out before touching the clipboard if anything is missing.
  const byItem = {};
  manifest.forEach(m => {
    const data = $.NSData.dataWithContentsOfFile(m.file);
    if (data.isNil() || Number(data.length) !== m.length) fail(`backup file missing or damaged: ${m.file}`);
    (byItem[m.item] = byItem[m.item] || []).push({ type: m.type, data });
  });
  pb.clearContents;
  const items = Object.keys(byItem).map(k => {
    const it = $.NSPasteboardItem.alloc.init;
    byItem[k].forEach(e => { if (!it.setDataForType(e.data, e.type)) fail(`can't set ${e.type}`); });
    return it;
  });
  if (items.length && !pb.writeObjects($(items))) fail('clipboard refused the restored items');
  // Verify: every saved type is back.
  const now = pb.pasteboardItems.isNil() ? [] : ObjC.unwrap(pb.pasteboardItems);
  if (now.length !== items.length) fail(`restored ${now.length} item(s), expected ${items.length}`);
  Object.keys(byItem).forEach((k, idx) => byItem[k].forEach(e => {
    if (now[idx].dataForType(e.type).isNil()) fail(`type ${e.type} missing after restore`);
  }));
  return `restored ${manifest.length} type(s)`;
}
