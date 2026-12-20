import 'proxy_profile.dart';

enum ConnectionPhase {
  disconnected,
  connecting,
  connected,
  disconnecting,
  error,
}

extension ConnectionPhaseX on ConnectionPhase {
  String get label => switch (this) {
    ConnectionPhase.disconnected => 'Не подключено',
    ConnectionPhase.connecting => 'Подключение…',
    ConnectionPhase.connected => 'Защищено',
    ConnectionPhase.disconnecting => 'Отключение…',
    ConnectionPhase.error => 'Ошибка',
  };

  bool get isBusy =>
      this == ConnectionPhase.connecting ||
      this == ConnectionPhase.disconnecting;

  bool get isActive =>
      this == ConnectionPhase.connected || this == ConnectionPhase.connecting;
}

/// Status snapshot returned by the native VPN bridge.
class CoreStatus {
  const CoreStatus({
    required this.phase,
    this.label,
    this.error,
    this.since,
    this.rxTotal = 0,
    this.txTotal = 0,
  });

  final ConnectionPhase phase;
  final String? label;
  final String? error;
  final DateTime? since;
  final int rxTotal;
  final int txTotal;

  static const CoreStatus disconnected = CoreStatus(
    phase: ConnectionPhase.disconnected,
  );

  factory CoreStatus.fromMap(Map<String, dynamic> map) {
    final phaseName = map['state'] as String? ?? 'disconnected';
    final phase = switch (phaseName) {
      'connecting' => ConnectionPhase.connecting,
      'connected' => ConnectionPhase.connected,
      'disconnecting' => ConnectionPhase.disconnecting,
      'error' => ConnectionPhase.error,
      _ => ConnectionPhase.disconnected,
    };
    final sinceRaw = map['since'];
    final sinceMillis = sinceRaw is num
        ? sinceRaw.toInt()
        : int.tryParse(sinceRaw?.toString() ?? '') ?? 0;
    return CoreStatus(
      phase: phase,
      label: map['label'] as String?,
      error: map['error'] as String?,
      since: sinceMillis > 0
          ? DateTime.fromMillisecondsSinceEpoch(sinceMillis)
          : null,
      rxTotal: (map['rxTotal'] as num?)?.toInt() ?? 0,
      txTotal: (map['txTotal'] as num?)?.toInt() ?? 0,
    );
  }
}

class CoreLog {
  const CoreLog({required this.id, required this.message, required this.time});

  final int id;
  final String message;
  final DateTime time;

  factory CoreLog.fromMap(Map<String, dynamic> map) => CoreLog(
    id: (map['id'] as num?)?.toInt() ?? 0,
    message: map['message']?.toString() ?? '',
    time: DateTime.fromMillisecondsSinceEpoch(
      (map['time'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
    ),
  );
}

class ImportResult {
  const ImportResult({
    this.profiles = const [],
    this.errors = const [],
    this.duplicates = 0,
  });

  final List<ProxyProfile> profiles;
  final List<String> errors;
  final int duplicates;

  bool get hasProfiles => profiles.isNotEmpty;
}

class SubscriptionInfo {
  const SubscriptionInfo({
    required this.url,
    this.title,
    this.upload = 0,
    this.download = 0,
    this.total = 0,
    this.expireAt,
    this.updatedAt,
  });

  final String url;
  final String? title;
  final int upload;
  final int download;
  final int total;
  final DateTime? expireAt;
  final DateTime? updatedAt;

  int get used => upload + download;

  SubscriptionInfo copyWith({
    String? title,
    int? upload,
    int? download,
    int? total,
    DateTime? expireAt,
    DateTime? updatedAt,
  }) => SubscriptionInfo(
    url: url,
    title: title ?? this.title,
    upload: upload ?? this.upload,
    download: download ?? this.download,
    total: total ?? this.total,
    expireAt: expireAt ?? this.expireAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'url': url,
    'title': title,
    'upload': upload,
    'download': download,
    'total': total,
    'expireAt': expireAt?.toIso8601String(),
    'updatedAt': updatedAt?.toIso8601String(),
  };

  factory SubscriptionInfo.fromJson(Map<String, dynamic> json) =>
      SubscriptionInfo(
        url: json['url'] as String? ?? '',
        title: json['title'] as String?,
        upload: (json['upload'] as num?)?.toInt() ?? 0,
        download: (json['download'] as num?)?.toInt() ?? 0,
        total: (json['total'] as num?)?.toInt() ?? 0,
        expireAt: DateTime.tryParse(json['expireAt'] as String? ?? ''),
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
      );
}
