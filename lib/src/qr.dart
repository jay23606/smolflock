import 'package:qr/qr.dart';

/// The modules of a QR code for [text]: true is dark.
List<List<bool>> qrModules(String text) {
  final image = QrImage(
    QrCode.fromData(data: text, errorCorrectLevel: QrErrorCorrectLevel.M),
  );
  return [
    for (var y = 0; y < image.moduleCount; y++)
      [for (var x = 0; x < image.moduleCount; x++) image.isDark(y, x)],
  ];
}

/// A QR code for a terminal, two rows per line of text.
///
/// Light modules are drawn and dark ones left empty, so it has to be shown as
/// light text on a dark background.
String qrText(String text) {
  const quiet = 2;
  final modules = qrModules(text);
  final size = modules.length + 2 * quiet;
  bool light(int x, int y) {
    final (mx, my) = (x - quiet, y - quiet);
    return mx < 0 ||
        my < 0 ||
        mx >= modules.length ||
        my >= modules.length ||
        !modules[my][mx];
  }

  return [
    for (var y = 0; y < size; y += 2)
      [
        for (var x = 0; x < size; x++)
          switch ((light(x, y), y + 1 < size && light(x, y + 1))) {
            (true, true) => '█',
            (true, false) => '▀',
            (false, true) => '▄',
            (false, false) => ' ',
          },
      ].join(),
  ].join('\n');
}
