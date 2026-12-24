// Every icon of the app, drawn from one vector: assets/brand/source/logo.svg
//   node tools/gen-icons.cjs
const fs = require('fs'), path = require('path');
const { createCanvas, loadImage } = require('canvas');
const root = path.join(__dirname, '..');
const svg = fs.readFileSync(path.join(root, 'assets/brand/source/logo.svg'), 'utf8');

/** `height` is the share of the square the logo takes. `flat` gives the one-colour version Android asks for. */
async function icon(file, size, { height = 0.72, ground = '#FFFFFF', flat, width = size } = {}) {
  let source = svg.replace('<svg ', `<svg width="${Math.round(size * height * 666 / 846)}" height="${Math.round(size * height)}" `);
  if (flat) source = source.replace(/url\(#[bg]\)/g, flat);
  const image = await loadImage(Buffer.from(source));
  const canvas = createCanvas(width, size), context = canvas.getContext('2d', { alpha: !ground });
  if (ground) { context.fillStyle = ground; context.fillRect(0, 0, width, size); }
  context.drawImage(image, (width - image.width) / 2, (size - image.height) / 2);
  const target = path.join(root, file);
  fs.mkdirSync(path.dirname(target), { recursive: true });
  // The App Store refuses an icon with transparency, even unused.
  fs.writeFileSync(target, ground ? canvas.toBuffer('image/png', { compressionLevel: 9 }) : canvas.toBuffer());
}

(async () => {
  const ios = 'ios/Runner/Assets.xcassets/';
  for (const entry of JSON.parse(fs.readFileSync(path.join(root, ios, 'AppIcon.appiconset/Contents.json'), 'utf8')).images) {
    await icon(`${ios}AppIcon.appiconset/${entry.filename}`, Math.round(parseFloat(entry.size) * parseInt(entry.scale, 10)));
  }
  for (const scale of [1, 2, 3]) await icon(`${ios}LaunchImage.imageset/LaunchImage${scale === 1 ? '' : `@${scale}x`}.png`, 120 * scale, { height: 1, ground: null });
  for (const [density, scale] of Object.entries({ mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 })) {
    const res = `android/app/src/main/res/mipmap-${density}/`;
    await icon(`${res}ic_launcher.png`, 48 * scale);
    // Adaptive icon: only the middle 66 of 108 units are always visible.
    await icon(`${res}ic_launcher_foreground.png`, 108 * scale, { height: 0.5, ground: null });
    await icon(`${res}ic_launcher_monochrome.png`, 108 * scale, { height: 0.5, ground: null, flat: '#000000' });
    await icon(`android/app/src/main/res/drawable-${density}/launch_logo.png`, 110 * scale, { height: 1, ground: null });
    await icon(`android/app/src/main/res/drawable-${density}/ic_notification.png`, 24 * scale, { height: 0.96, ground: null, flat: '#FFFFFF' });
  }
  for (const size of [192, 512, 1024]) await icon(`web/icons/Icon-${size}.png`, size);
  for (const size of [192, 512]) await icon(`web/icons/Icon-maskable-${size}.png`, size, { height: 0.56 });
  await icon('web/icons/apple-icon-180.png', 180);
  await icon('web/favicon.png', 32, { height: 0.94, ground: null });
  await icon('assets/brand/logo_adp.png', 512, { height: 1, ground: null, width: 403 });
  await icon('store/icon-1024.png', 1024);
  await icon('store/icon-512.png', 512);
  await icon('store/feature-graphic-1024x500.png', 500, { height: 0.62, width: 1024 });
  console.log('Icons written.');
})();
