import 'package:shared_preferences/shared_preferences.dart';

/// Favorit mod + folder mod yang tersimpan.
///
/// - Folder mod disimpan di key `mod_folder`: dipilih sekali, dipakai
///   terus sampai user tekan "Ganti Folder".
/// - Favorit disimpan sebagai set path skeleton di key `favorites`.
class FavoritesStore {
  static const String modFolderKey = 'mod_folder';
  static const String favoritesKey = 'favorites';

  final SharedPreferences prefs;

  FavoritesStore(this.prefs);

  static Future<FavoritesStore> load() async {
    return FavoritesStore(await SharedPreferences.getInstance());
  }

  String? get modFolder => prefs.getString(modFolderKey);

  Future<void> setModFolder(String path) =>
      prefs.setString(modFolderKey, path);

  Future<void> clearModFolder() => prefs.remove(modFolderKey);

  Set<String> get favorites =>
      prefs.getStringList(favoritesKey)?.toSet() ?? <String>{};

  bool isFavorite(String skeletonPath) => favorites.contains(skeletonPath);

  Future<void> toggleFavorite(String skeletonPath) async {
    final current = favorites;
    if (current.contains(skeletonPath)) {
      current.remove(skeletonPath);
    } else {
      current.add(skeletonPath);
    }
    await prefs.setStringList(favoritesKey, current.toList());
  }
}
