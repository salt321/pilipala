import 'playlist_video.dart';

enum OfflinePlayMode {
  sequential('顺序播放'),
  listRepeat('列表循环'),
  singleRepeat('单曲循环'),
  shuffle('随机播放');

  const OfflinePlayMode(this.label);
  final String label;

  static OfflinePlayMode fromValue(Object? value) => values.firstWhere(
        (mode) => mode.name == value,
        orElse: () => sequential,
      );
}

class OfflinePlaylist {
  const OfflinePlaylist({
    required this.id,
    required this.name,
    required this.cacheKeys,
    required this.createdAt,
    required this.updatedAt,
    this.playMode = OfflinePlayMode.sequential,
    this.videos = const {},
  });

  final String id;
  final String name;
  final List<String> cacheKeys;
  final DateTime createdAt;
  final DateTime updatedAt;
  final OfflinePlayMode playMode;
  final Map<String, PlaylistVideo> videos;

  factory OfflinePlaylist.fromJson(Map<String, dynamic> json) {
    return OfflinePlaylist(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '未命名播放列表',
      playMode: OfflinePlayMode.fromValue(json['playMode']),
      videos: Map.unmodifiable({
        for (final value in (json['videos'] as List? ?? const []))
          PlaylistVideo.fromJson(Map<String, dynamic>.from(value)).key:
              PlaylistVideo.fromJson(Map<String, dynamic>.from(value)),
      }),
      cacheKeys: (json['cacheKeys'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'playMode': playMode.name,
      'cacheKeys': cacheKeys,
      'videos': videos.values.map((item) => item.toJson()).toList(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  OfflinePlaylist copyWith({
    String? name,
    List<String>? cacheKeys,
    DateTime? updatedAt,
    OfflinePlayMode? playMode,
    Map<String, PlaylistVideo>? videos,
  }) {
    return OfflinePlaylist(
      id: id,
      name: name ?? this.name,
      cacheKeys: cacheKeys ?? this.cacheKeys,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      playMode: playMode ?? this.playMode,
      videos: videos ?? this.videos,
    );
  }
}
