/// Parser nama file gambar (texture page) dari isi file `.atlas` Spine.
///
/// Format atlas: tiap halaman texture diawali satu baris nama file gambar
/// (mis. `char000101.png`), lalu baris `size: ...`, `filter: ...`, dst,
/// baru kemudian daftar region. Jadi baris nama gambar dikenali dari:
/// baris itu berakhiran `.png`/`.jpg` DAN baris non-kosong berikutnya
/// diawali `size:`.
///
/// Contoh (Lathel, satu halaman):
/// ```text
/// char000101.png
/// size:2048,512
/// filter:Linear,Linear
/// Cloak_1
/// ...
/// ```
/// Contoh cutscene (dua halaman): `cutscene_char000101.png` lalu
/// `cutscene_char000101_2.png` di halaman kedua.
class AtlasParser {
  static List<String> pageImages(String atlasText) {
    final lines = atlasText.split('\n');
    final images = <String>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final lower = line.toLowerCase();
      if (!lower.endsWith('.png') &&
          !lower.endsWith('.jpg') &&
          !lower.endsWith('.jpeg')) {
        continue;
      }
      var j = i + 1;
      while (j < lines.length && lines[j].trim().isEmpty) {
        j++;
      }
      if (j < lines.length &&
          lines[j].trim().toLowerCase().startsWith('size:')) {
        if (!images.contains(line)) images.add(line);
      }
    }
    return images;
  }
}
