-- Apple's own symbols (SF Symbols), which hs.image can't load: macOS draws them
-- here through JavaScript for Automation, inside Hammerspoon (no process
-- started; ~90 ms for four, so once, at load). Nothing of Apple's is in this
-- repo. Returns name → { image, url (a PNG data URL), w, h in points }, black on
-- transparent, to be tinted; a name is missing if macOS couldn't draw it.
local SCRIPT = [[
ObjC.import('AppKit');
(function () {
  const scale = 4, out = {};
  for (const name of %s) {
    const plain = $.NSImage.imageWithSystemSymbolNameAccessibilityDescription(name, $());
    if (plain.isNil()) continue;
    const image = plain.imageWithSymbolConfiguration(
      $.NSImageSymbolConfiguration.configurationWithPointSizeWeightScale(%d, $.NSFontWeightMedium, 2));
    const w = image.size.width, h = image.size.height;
    const bitmap = $.NSBitmapImageRep.alloc.initWithBitmapDataPlanesPixelsWidePixelsHighBitsPerSampleSamplesPerPixelHasAlphaIsPlanarColorSpaceNameBytesPerRowBitsPerPixel(
      null, Math.ceil(w * scale), Math.ceil(h * scale), 8, 4, true, false, $.NSCalibratedRGBColorSpace, 0, 0);
    $.NSGraphicsContext.saveGraphicsState;
    $.NSGraphicsContext.setCurrentContext($.NSGraphicsContext.graphicsContextWithBitmapImageRep(bitmap));
    image.drawInRect($.NSMakeRect(0, 0, w * scale, h * scale));
    $.NSGraphicsContext.restoreGraphicsState;
    out[name] = { w, h, url: 'data:image/png;base64,' +
      bitmap.representationUsingTypeProperties(4, $()).base64EncodedStringWithOptions(0).js };
  }
  return JSON.stringify(out);
})()]]

return function(names, size)
    local ok, json = hs.osascript.javascript(string.format(SCRIPT, hs.json.encode(names), size))
    if not ok or type(json) ~= "string" then return {} end
    local symbols = hs.json.decode(json)
    for _, symbol in pairs(symbols) do
        symbol.image = hs.image.imageFromURL(symbol.url)
    end
    return symbols
end
