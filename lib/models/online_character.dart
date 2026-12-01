/// Satu entri karakter dari katalog online Jelosus2/BD2-L2D-Viewer
/// (file `src/utils/character_list.ts` di repo itu).
///
/// Contoh entri di file itu:
/// ```ts
/// "000101": {
///   "charName": "Lathel",
///   "costumeName": "Herb Tracker",
///   "spine": "char000101",
///   "cutscene": "cutscene_char000101",
///   "dating": "",
///   "audio": "Char000101_BattleReady"
/// }
/// ```
class OnlineCharacter {
  const OnlineCharacter({
    required this.id,
    required this.charName,
    required this.costumeName,
    required this.spine,
    required this.cutscene,
    required this.dating,
    required this.audio,
  });

  /// ID katalog, mis. `000101` atau `101101_c`. Ini juga nama folder
  /// aset di repo Jelosus2: `src/assets/spines/<id>/`.
  final String id;

  final String charName;
  final String costumeName;

  /// Nama file skeleton tanpa ekstensi, mis. `char000101` atau
  /// `npc000005`. File-nya ada di folder `<id>/` sebagai
  /// `<spine>.skel` (atau `.json`) + `<spine>.atlas` + PNG.
  final String spine;

  /// Nama file cutscene tanpa ekstensi (mis. `cutscene_char000101`),
  /// atau string kosong kalau tidak ada. File-nya di
  /// `<id>/cutscene/<cutscene>.skel` + `.atlas` + PNG.
  final String cutscene;

  /// Nama file dating tanpa ekstensi (mis. `illust_dating10`),
  /// atau string kosong. File-nya di `<id>/dating/<dating>.*`.
  final String dating;

  /// Nama file audio battle-ready (tanpa ekstensi), atau kosong.
  final String audio;

  bool get isNpc => charName.contains('(Npc)');

  bool get hasCutscene => cutscene.isNotEmpty;

  bool get hasDating => dating.isNotEmpty;

  /// Label tampilan, mis. `Lathel — Herb Tracker`.
  String get displayName => '$charName — $costumeName';

  /// Varian Spine yang bisa di-download untuk karakter ini.
  List<OnlineVariant> get variants {
    final list = <OnlineVariant>[
      OnlineVariant(
        kind: OnlineVariantKind.main,
        label: 'Utama',
        baseName: spine,
        subfolder: '',
      ),
    ];
    if (hasCutscene) {
      list.add(OnlineVariant(
        kind: OnlineVariantKind.cutscene,
        label: 'Cutscene',
        baseName: cutscene,
        subfolder: 'cutscene',
      ));
    }
    if (hasDating) {
      list.add(OnlineVariant(
        kind: OnlineVariantKind.dating,
        label: 'Dating',
        baseName: dating,
        subfolder: 'dating',
      ));
    }
    return list;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'charName': charName,
        'costumeName': costumeName,
        'spine': spine,
        'cutscene': cutscene,
        'dating': dating,
        'audio': audio,
      };

  factory OnlineCharacter.fromJson(Map<String, dynamic> json) {
    return OnlineCharacter(
      id: json['id'] as String? ?? '',
      charName: json['charName'] as String? ?? '',
      costumeName: json['costumeName'] as String? ?? '',
      spine: json['spine'] as String? ?? '',
      cutscene: json['cutscene'] as String? ?? '',
      dating: json['dating'] as String? ?? '',
      audio: json['audio'] as String? ?? '',
    );
  }
}

enum OnlineVariantKind { main, cutscene, dating }

/// Satu set Spine yang bisa di-download: utama, cutscene, atau dating.
class OnlineVariant {
  const OnlineVariant({
    required this.kind,
    required this.label,
    required this.baseName,
    required this.subfolder,
  });

  final OnlineVariantKind kind;

  /// Label untuk UI: `Utama`, `Cutscene`, atau `Dating`.
  final String label;

  /// Nama file tanpa ekstensi, mis. `char000101`.
  final String baseName;

  /// Subfolder di dalam folder karakter: ``, `cutscene`, atau `dating`.
  final String subfolder;

  /// Kunci folder cache lokal, mis. `000101` atau `000101__cutscene`.
  String cacheKey(String characterId) {
    if (kind == OnlineVariantKind.main) return characterId;
    return '${characterId}__${kind.name}';
  }
}
