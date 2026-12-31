import 'package:flutter/foundation.dart';

enum LibraryStatus { ready, generating, failed }

String formatBytes(int bytes) {
  if (bytes >= 1000000) {
    return '${(bytes / 1000000).toStringAsFixed(2)} MB';
  }
  if (bytes >= 1000) {
    return '${(bytes / 1000).round()} KB';
  }
  return '$bytes B';
}

class LibraryItem {
  LibraryItem({
    required this.id,
    required this.name,
    this.thumbAsset,
    required this.triangles,
    required this.vertexCount,
    required this.bytes,
    required this.gridResolution,
    required this.precision,
    required this.timeLabel,
    required this.status,
    this.progress = 0,
    this.favorite = false,
    this.failureReason,
    this.modelAsset,
    this.modelPath,
    this.sourceAsset,
    this.sourceBytes,
  });

  final String id;
  String name;
  final String? thumbAsset;
  final int triangles;
  final int vertexCount;
  final int bytes;
  final int gridResolution;
  final String precision;
  final String timeLabel;
  final LibraryStatus status;
  final double progress;
  bool favorite;
  final String? failureReason;
  final String? modelAsset;
  final String? modelPath;
  final String? sourceAsset;
  final Uint8List? sourceBytes;

  bool get isReady => status == LibraryStatus.ready;
  String get sizeLabel => formatBytes(bytes);
}

class PrototypeStore extends ChangeNotifier {
  PrototypeStore._();

  static final PrototypeStore instance = PrototypeStore._();

  static const List<int> resolutionOptions = [64, 96, 128, 160];
  static const List<String> precisionOptions = ['FP16', 'INT8'];

  final List<LibraryItem> _items = [
    LibraryItem(
      id: 'dog-128',
      name: '沙灘狗',
      thumbAsset: 'assets/images/dog_thumb.jpg',
      triangles: 22856,
      vertexCount: 11428,
      bytes: 458092,
      gridResolution: 128,
      precision: 'FP16',
      timeLabel: '剛剛',
      status: LibraryStatus.ready,
      favorite: true,
      modelAsset: 'assets/models/dog.glb',
      sourceAsset: 'assets/images/dog_beach.jpg',
    ),
    LibraryItem(
      id: 'avocado-128',
      name: '牛油果',
      thumbAsset: 'assets/images/avocado_thumb.jpg',
      triangles: 19984,
      vertexCount: 9994,
      bytes: 400684,
      gridResolution: 128,
      precision: 'FP16',
      timeLabel: '昨天',
      status: LibraryStatus.ready,
      modelAsset: 'assets/models/avocado.glb',
      sourceAsset: 'assets/images/avocado_cutout.png',
    ),
    LibraryItem(
      id: 'pebble-128',
      name: '海邊小石',
      triangles: 0,
      vertexCount: 0,
      bytes: 0,
      gridResolution: 128,
      precision: 'FP16',
      timeLabel: '正在生成',
      status: LibraryStatus.generating,
      progress: 0.62,
      modelAsset: 'assets/models/dog.glb',
      sourceAsset: 'assets/images/dog_beach.jpg',
    ),
    LibraryItem(
      id: 'old-photo',
      name: '舊照片',
      triangles: 0,
      vertexCount: 0,
      bytes: 0,
      gridResolution: 96,
      precision: 'FP16',
      timeLabel: '2 天前',
      status: LibraryStatus.failed,
      failureReason: '記憶體不足 · 建議改用 96³',
      modelAsset: 'assets/models/dog.glb',
      sourceAsset: 'assets/images/dog_beach.jpg',
    ),
  ];

  List<LibraryItem> get items => List.unmodifiable(_items);

  String precision = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? 'INT8'
      : 'FP16';
  int resolution = 128;
  String themeChoice = '淺色';

  int get totalBytes => _items.fold(0, (sum, item) => sum + item.bytes);

  int get readyCount => _items.where((item) => item.isReady).length;

  LibraryItem? byId(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  void toggleFavorite(String id) {
    final item = byId(id);
    if (item == null) return;
    item.favorite = !item.favorite;
    notifyListeners();
  }

  void rename(String id, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final item = byId(id);
    if (item == null) return;
    item.name = trimmed;
    notifyListeners();
  }

  void setPrecision(String value) {
    precision = value;
    notifyListeners();
  }

  void setResolution(int value) {
    resolution = value;
    notifyListeners();
  }

  void setThemeChoice(String value) {
    themeChoice = value;
    notifyListeners();
  }

  void remove(String id) {
    _items.removeWhere((item) => item.id == id);
    notifyListeners();
  }

  void insertItem(int index, LibraryItem item) {
    final safeIndex = index.clamp(0, _items.length).toInt();
    _items.insert(safeIndex, item);
    notifyListeners();
  }

  void clearAll() {
    _items.clear();
    notifyListeners();
  }
}
