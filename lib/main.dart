import 'dart:io';
import 'whatsapp_screen.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:open_filex/open_filex.dart';

void main() {
  runApp(const SwipeFileCleanerApp());
}

// ---------------------------------------------------------
// Deletion Stats Helper (With Restore, Backup & Reset)
// ---------------------------------------------------------
class DeletionStats {
  static const String backupPath =
      '/storage/emulated/0/Download/swipe_cleaner_stats_backup.txt';

  // আপনার স্ক্রিনশট থেকে নেওয়া বর্তমান হিসাব (শুধু প্রথমবার রিস্টোরের জন্য)
  static const int _initialLast = 4687134;    // 4.47 MB
  static const int _initialToday = 93678174;  // 89.33 MB
  static const int _initialWeek = 432801577;  // 412.71 MB
  static const int _initialTotal = 432801577; // 412.71 MB

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0.00 MB';
    double mb = bytes / (1024 * 1024);
    if (mb < 0.01) {
      double kb = bytes / 1024;
      return '${kb.toStringAsFixed(1)} KB (${mb.toStringAsFixed(3)} MB)';
    }
    return '${mb.toStringAsFixed(2)} MB';
  }

  static String todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  static String weekKey() {
    final now = DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    return '${monday.year}-${monday.month.toString().padLeft(2, '0')}-${monday.day.toString().padLeft(2, '0')}';
  }

  static Future<void> initAndRestore() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      if (!(prefs.getBool('stats_restored_v2') ?? false)) {
        if ((prefs.getInt('total_deleted_bytes') ?? 0) == 0) {
          await prefs.setInt('last_session_deleted_bytes', _initialLast);
          await prefs.setInt('day_deleted_bytes_${todayKey()}', _initialToday);
          await prefs.setInt('week_deleted_bytes_${weekKey()}', _initialWeek);
          await prefs.setInt('total_deleted_bytes', _initialTotal);
        }
        await prefs.setBool('stats_restored_v2', true);
      }

      final backupFile = File(backupPath);
      if (await backupFile.exists()) {
        final content = await backupFile.readAsString();
        final lines = content.split('\n');
        if (lines.length >= 4) {
          final bTotal = int.tryParse(lines[0].trim()) ?? 0;
          final bLast = int.tryParse(lines[1].trim()) ?? 0;
          final bToday = int.tryParse(lines[2].trim()) ?? 0;
          final bWeek = int.tryParse(lines[3].trim()) ?? 0;
          final currentTotal = prefs.getInt('total_deleted_bytes') ?? 0;
          if (bTotal > currentTotal) {
            await prefs.setInt('total_deleted_bytes', bTotal);
            await prefs.setInt('last_session_deleted_bytes', bLast);
            await prefs.setInt('day_deleted_bytes_${todayKey()}', bToday);
            await prefs.setInt('week_deleted_bytes_${weekKey()}', bWeek);
          }
        }
      }
    } catch (e) {
      debugPrint('Stats restore error: $e');
    }
  }

  static Future<void> _saveBackup(SharedPreferences prefs) async {
    try {
      final total = prefs.getInt('total_deleted_bytes') ?? 0;
      final last = prefs.getInt('last_session_deleted_bytes') ?? 0;
      final today = prefs.getInt('day_deleted_bytes_${todayKey()}') ?? 0;
      final week = prefs.getInt('week_deleted_bytes_${weekKey()}') ?? 0;
      final file = File(backupPath);
      await file.writeAsString('$total\n$last\n$today\n$week');
    } catch (e) {
      debugPrint('Stats backup error: $e');
    }
  }

  static Future<void> recordDeletion(int bytes) async {
    if (bytes <= 0) return;
    await initAndRestore();
    final prefs = await SharedPreferences.getInstance();

    final int total = prefs.getInt('total_deleted_bytes') ?? 0;
    final int today = prefs.getInt('day_deleted_bytes_${todayKey()}') ?? 0;
    final int week = prefs.getInt('week_deleted_bytes_${weekKey()}') ?? 0;

    await prefs.setInt('total_deleted_bytes', total + bytes);
    await prefs.setInt('last_session_deleted_bytes', bytes);
    await prefs.setInt('day_deleted_bytes_${todayKey()}', today + bytes);
    await prefs.setInt('week_deleted_bytes_${weekKey()}', week + bytes);
    await _saveBackup(prefs);
  }

  static Future<void> resetStats() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('total_deleted_bytes', 0);
    await prefs.setInt('last_session_deleted_bytes', 0);
    await prefs.setInt('day_deleted_bytes_${todayKey()}', 0);
    await prefs.setInt('week_deleted_bytes_${weekKey()}', 0);
    await prefs.setBool('stats_restored_v2', true);

    try {
      final file = File(backupPath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('Backup delete error: $e');
    }
  }

  static Future<Map<String, int>> getStats() async {
    await initAndRestore();
    final prefs = await SharedPreferences.getInstance();
    return {
      'last': prefs.getInt('last_session_deleted_bytes') ?? 0,
      'today': prefs.getInt('day_deleted_bytes_${todayKey()}') ?? 0,
      'week': prefs.getInt('week_deleted_bytes_${weekKey()}') ?? 0,
      'total': prefs.getInt('total_deleted_bytes') ?? 0,
    };
  }
}

class SwipeFileCleanerApp extends StatelessWidget {
  const SwipeFileCleanerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Swipe File Cleaner',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<File> randomFiles = [];
  List<File> deleteList = [];
  bool isLoading = false;
  int currentIndex = 0;

  Set<String> keptFiles = {};
  SharedPreferences? prefs;

  @override
  void initState() {
    super.initState();
    _initPrefsAndLoad();
  }

  Future<void> _initPrefsAndLoad() async {
    prefs = await SharedPreferences.getInstance();
    keptFiles = (prefs?.getStringList('kept_files') ?? []).toSet();
    await DeletionStats.initAndRestore();
    requestPermissionsAndLoadFiles();
  }

  Future<void> _saveKeptFile(String path) async {
    keptFiles.add(path);
    await prefs?.setStringList('kept_files', keptFiles.toList());
  }

  Future<void> _removeKeptFile(String path) async {
    keptFiles.remove(path);
    await prefs?.setStringList('kept_files', keptFiles.toList());
  }

  Future<void> requestPermissionsAndLoadFiles() async {
    setState(() {
      isLoading = true;
    });

    var status = await Permission.manageExternalStorage.request();

    if (status.isGranted) {
      await loadRandomFiles();
    } else {
      setState(() {
        isLoading = false;
      });
      _showPermissionDialog();
    }
  }

  Future<void> loadRandomFiles() async {
    try {
      List<File> allFiles = [];
      Directory externalDir = Directory('/storage/emulated/0/');

      if (await externalDir.exists()) {
        await _scanDirectorySafely(externalDir, allFiles);
      }

      allFiles.shuffle();
      setState(() {
        randomFiles = allFiles.take(20).toList();
        currentIndex = 0;
        isLoading = false;
      });
    } catch (e) {
      setState(() {
        isLoading = false;
      });
      debugPrint("File loading error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error reading files: $e')),
        );
      }
    }
  }

  Future<void> _scanDirectorySafely(Directory dir, List<File> allFiles) async {
    try {
      final List<FileSystemEntity> entities =
          await dir.list(followLinks: false).toList();

      for (var entity in entities) {
        if (entity is File) {
          if (entity.path == DeletionStats.backupPath) continue;
          if (!keptFiles.contains(entity.path)) {
            allFiles.add(entity);
          }
        } else if (entity is Directory) {
          String path = entity.path.toLowerCase();
          if (path.endsWith('/android') ||
              path.contains('/android/data') ||
              path.contains('/android/obb')) {
            continue;
          }
          await _scanDirectorySafely(entity, allFiles);
        }
      }
    } catch (e) {
      debugPrint("Skipping restricted folder: ${dir.path}");
    }
  }

  void _showPermissionDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Permission Required'),
        content: const Text('This app needs "All Files Access" permission.'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              openAppSettings();
            },
            child: const Text('Open Settings'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              requestPermissionsAndLoadFiles();
            },
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  void handleAction(String action) {
    File currentFile = randomFiles[currentIndex];

    if (action == 'delete') {
      deleteList.add(currentFile);
    } else if (action == 'keep') {
      _saveKeptFile(currentFile.path);
    } else if (action == 'skip') {
      // Skip
    }

    setState(() {
      currentIndex++;
    });
  }

  Future<void> _openFile(File file) async {
    try {
      final result = await OpenFilex.open(file.path);
      if (result.type != ResultType.done) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not open file: ${result.message}')),
          );
        }
      }
    } catch (e) {
      debugPrint("Error opening file: $e");
    }
  }

  Widget buildFilePreview(File file) {
    String ext = p.extension(file.path).toLowerCase();
    String mimeType = lookupMimeType(file.path) ?? '';

    if (mimeType.startsWith('image/') &&
        (ext == '.jpg' ||
            ext == '.jpeg' ||
            ext == '.png' ||
            ext == '.gif' ||
            ext == '.webp')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.file(
          file,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) {
            return const Icon(Icons.broken_image, size: 80, color: Colors.grey);
          },
        ),
      );
    } else if (mimeType.startsWith('video/') ||
        ext == '.mp4' ||
        ext == '.mkv' ||
        ext == '.avi') {
      return const Icon(Icons.video_file, size: 80, color: Colors.redAccent);
    } else if (mimeType.startsWith('audio/') ||
        ext == '.mp3' ||
        ext == '.wav') {
      return const Icon(Icons.audio_file, size: 80, color: Colors.orangeAccent);
    } else if (mimeType == 'application/pdf' || ext == '.pdf') {
      return const Icon(Icons.picture_as_pdf, size: 80, color: Colors.red);
    } else if (ext == '.zip' || ext == '.rar' || ext == '.7z') {
      return const Icon(Icons.folder_zip, size: 80, color: Colors.brown);
    } else if (mimeType.startsWith('text/') || ext == '.txt') {
      return const Icon(Icons.text_snippet, size: 80, color: Colors.blueGrey);
    } else if (ext == '.apk') {
      return const Icon(Icons.android, size: 80, color: Colors.green);
    } else {
      return const Icon(Icons.insert_drive_file, size: 80, color: Colors.blue);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Swipe File Cleaner'),
        actions: [
          IconButton(
            icon: const Icon(Icons.bar_chart, color: Colors.purple),
            tooltip: 'Deletion Stats',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const StatsScreen(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.chat, color: Colors.green),
            tooltip: 'WhatsApp Cleaner',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const WhatsAppScreen(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.folder_special, color: Colors.blue),
            tooltip: 'Kept Files',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => KeptFilesScreen(
                    keptPaths: keptFiles.toList(),
                    onRemove: (path) async {
                      await _removeKeptFile(path);
                      setState(() {});
                    },
                  ),
                ),
              ).then((_) => loadRandomFiles());
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete_forever, color: Colors.red),
            onPressed: () {
              if (deleteList.isNotEmpty) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => DeleteConfirmationScreen(
                      filesToDelete: deleteList,
                    ),
                  ),
                ).then((_) {
                  deleteList.clear();
                  loadRandomFiles();
                });
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('No files selected for deletion.')),
                );
              }
            },
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : randomFiles.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'No files found or permission denied.',
                        style: TextStyle(fontSize: 16),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: () => requestPermissionsAndLoadFiles(),
                        child: const Text('Grant Permission & Reload'),
                      ),
                    ],
                  ),
                )
              : currentIndex >= randomFiles.length
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text('All files reviewed!',
                              style: TextStyle(fontSize: 20)),
                          const SizedBox(height: 20),
                          ElevatedButton(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      DeleteConfirmationScreen(
                                    filesToDelete: deleteList,
                                  ),
                                ),
                              ).then((_) {
                                deleteList.clear();
                                loadRandomFiles();
                              });
                            },
                            child: Text(
                                'Review & Delete (${deleteList.length})'),
                          ),
                          const SizedBox(height: 10),
                          ElevatedButton(
                            onPressed: () => loadRandomFiles(),
                            child: const Text('Load 20 More Files'),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        LinearProgressIndicator(
                          value: (currentIndex + 1) / randomFiles.length,
                          minHeight: 8,
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Dismissible(
                              key: Key(randomFiles[currentIndex].path),
                              direction: DismissDirection.horizontal,
                              background: Container(
                                color: Colors.green,
                                alignment: Alignment.centerLeft,
                                padding: const EdgeInsets.only(left: 20),
                                child: const Icon(Icons.bookmark_add,
                                    color: Colors.white, size: 40),
                              ),
                              secondaryBackground: Container(
                                color: Colors.red,
                                alignment: Alignment.centerRight,
                                padding: const EdgeInsets.only(right: 20),
                                child: const Icon(Icons.delete,
                                    color: Colors.white, size: 40),
                              ),
                              onDismissed: (direction) {
                                if (direction == DismissDirection.endToStart) {
                                  handleAction('delete');
                                } else {
                                  handleAction('keep');
                                }
                              },
                              child: Card(
                                elevation: 4,
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(20.0),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        buildFilePreview(
                                            randomFiles[currentIndex]),
                                        const SizedBox(height: 20),
                                        Text(
                                          randomFiles[currentIndex]
                                              .path
                                              .split('/')
                                              .last,
                                          style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold),
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 5),
                                        Text(
                                          randomFiles[currentIndex]
                                              .parent
                                              .path,
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: Colors.grey,
                                              fontStyle: FontStyle.italic),
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          'Size: ${(randomFiles[currentIndex].lengthSync() / (1024 * 1024)).toStringAsFixed(2)} MB',
                                          style: const TextStyle(
                                              fontSize: 14,
                                              color: Colors.grey),
                                        ),
                                        const SizedBox(height: 20),
                                        OutlinedButton.icon(
                                          onPressed: () => _openFile(
                                              randomFiles[currentIndex]),
                                          icon: const Icon(Icons.open_in_new),
                                          label: const Text('Open File'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              FloatingActionButton(
                                heroTag: 'keep',
                                backgroundColor: Colors.green,
                                onPressed: () => handleAction('keep'),
                                child: const Icon(Icons.check,
                                    color: Colors.white),
                              ),
                              FloatingActionButton(
                                heroTag: 'skip',
                                backgroundColor: Colors.grey,
                                onPressed: () => handleAction('skip'),
                                child: const Icon(Icons.skip_next,
                                    color: Colors.white),
                              ),
                              FloatingActionButton(
                                heroTag: 'delete',
                                backgroundColor: Colors.red,
                                onPressed: () => handleAction('delete'),
                                child: const Icon(Icons.delete,
                                    color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
    );
  }
}

// ---------------------------------------------------------
// Deletion Stats Screen (With Reset Button)
// ---------------------------------------------------------
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  Map<String, int> stats = {'last': 0, 'today': 0, 'week': 0, 'total': 0};
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() => loading = true);
    final data = await DeletionStats.getStats();
    setState(() {
      stats = data;
      loading = false;
    });
  }

  Future<void> _confirmReset() async {
    final bool? result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('স্ট্যাট রিসেট করবেন?'),
        content: const Text(
          'আপনি কি নিশ্চিত যে সব ডিলিট হিসাব (আজ, সপ্তাহ, মোট) শূন্য করে দিতে চান? এটি ফিরিয়ে আনা যাবে না।',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('বাতিল'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('রিসেট করুন'),
          ),
        ],
      ),
    );

    if (result == true) {
      await DeletionStats.resetStats();
      await _loadStats();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('সব স্ট্যাট শূন্য করা হয়েছে!')),
        );
      }
    }
  }

  Widget _statTile({
    required IconData icon,
    required Color color,
    required String title,
    required int bytes,
  }) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.15),
          child: Icon(icon, color: color),
        ),
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.bold)),
        trailing: Text(
          DeletionStats.formatBytes(bytes),
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Deletion Statistics'),
        actions: [
          IconButton(
            icon: const Icon(Icons.restart_alt, color: Colors.red),
            tooltip: 'Reset Stats',
            onPressed: _confirmReset,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadStats,
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.symmetric(vertical: 16),
              children: [
                _statTile(
                  icon: Icons.history,
                  color: Colors.blue,
                  title: 'সর্বশেষ ডিলিট',
                  bytes: stats['last'] ?? 0,
                ),
                _statTile(
                  icon: Icons.today,
                  color: Colors.green,
                  title: 'আজ ডিলিট হয়েছে',
                  bytes: stats['today'] ?? 0,
                ),
                _statTile(
                  icon: Icons.date_range,
                  color: Colors.orange,
                  title: 'এই সপ্তাহে ডিলিট হয়েছে',
                  bytes: stats['week'] ?? 0,
                ),
                _statTile(
                  icon: Icons.storage,
                  color: Colors.red,
                  title: 'এ পর্যন্ত মোট ডিলিট হয়েছে',
                  bytes: stats['total'] ?? 0,
                ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------
// Kept Files Screen (With Confirmation Dialog)
// ---------------------------------------------------------
class KeptFilesScreen extends StatefulWidget {
  final List<String> keptPaths;
  final Function(String) onRemove;

  const KeptFilesScreen(
      {super.key, required this.keptPaths, required this.onRemove});

  @override
  State<KeptFilesScreen> createState() => _KeptFilesScreenState();
}

class _KeptFilesScreenState extends State<KeptFilesScreen> {
  late List<String> currentPaths;

  @override
  void initState() {
    super.initState();
    currentPaths = List.from(widget.keptPaths);
  }

  Widget buildFilePreview(File file) {
    String ext = p.extension(file.path).toLowerCase();
    if (ext == '.jpg' ||
        ext == '.jpeg' ||
        ext == '.png' ||
        ext == '.gif' ||
        ext == '.webp') {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(file,
            width: 50,
            height: 50,
            fit: BoxFit.cover,
            errorBuilder: (c, e, s) => const Icon(Icons.broken_image)),
      );
    } else if (ext == '.mp4' || ext == '.mkv' || ext == '.avi') {
      return const Icon(Icons.video_file, size: 40, color: Colors.redAccent);
    } else if (ext == '.mp3' || ext == '.wav') {
      return const Icon(Icons.audio_file,
          size: 40, color: Colors.orangeAccent);
    } else if (ext == '.pdf') {
      return const Icon(Icons.picture_as_pdf, size: 40, color: Colors.red);
    } else {
      return const Icon(Icons.insert_drive_file, size: 40, color: Colors.blue);
    }
  }

  Future<bool> _confirmDelete(String path) async {
    final bool? result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('ফাইল মুছে ফেলবেন?'),
        content: Text(
          'আপনি কি নিশ্চিত যে "${p.basename(path)}" ফাইলটি ফোন থেকে স্থায়ীভাবে মুছে ফেলতে চান?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('বাতিল'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('মুছে ফেলুন'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Kept Files')),
      body: currentPaths.isEmpty
          ? const Center(child: Text('No kept files yet.'))
          : ListView.builder(
              itemCount: currentPaths.length,
              itemBuilder: (context, index) {
                File file = File(currentPaths[index]);
                bool exists = file.existsSync();

                return Dismissible(
                  key: Key(currentPaths[index]),
                  background: Container(
                    color: Colors.red,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Icon(Icons.delete, color: Colors.white),
                  ),
                  direction: DismissDirection.endToStart,
                  confirmDismiss: (direction) async {
                    return await _confirmDelete(currentPaths[index]);
                  },
                  onDismissed: (direction) async {
                    int deletedBytes = 0;
                    if (exists) {
                      try {
                        deletedBytes = file.lengthSync();
                        file.deleteSync();
                      } catch (e) {
                        debugPrint("Error deleting file: $e");
                        deletedBytes = 0;
                      }
                    }

                    if (deletedBytes > 0) {
                      await DeletionStats.recordDeletion(deletedBytes);
                    }

                    widget.onRemove(currentPaths[index]);
                    setState(() {
                      currentPaths.removeAt(index);
                    });

                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            exists
                                ? 'ফাইল ডিলিট হয়েছে (${DeletionStats.formatBytes(deletedBytes)})!'
                                : 'ফাইল পাওয়া যায়নি, তালিকা থেকে বাদ দেওয়া হয়েছে।',
                          ),
                        ),
                      );
                    }
                  },
                  child: ListTile(
                    onTap: () {
                      if (exists) {
                        OpenFilex.open(file.path);
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('File not found!')),
                        );
                      }
                    },
                    leading: exists
                        ? buildFilePreview(file)
                        : const Icon(Icons.error, color: Colors.grey),
                    title: Text(
                      p.basename(currentPaths[index]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      exists ? currentPaths[index] : 'File not found',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10),
                    ),
                    trailing: IconButton(
                      icon: const Icon(Icons.undo, color: Colors.blue),
                      tooltip: 'Un-keep',
                      onPressed: () {
                        widget.onRemove(currentPaths[index]);
                        setState(() {
                          currentPaths.removeAt(index);
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content:
                                  Text('File moved back to Swipe List.')),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
    );
  }
}

// ---------------------------------------------------------
// Delete Confirmation Screen
// ---------------------------------------------------------
class DeleteConfirmationScreen extends StatefulWidget {
  final List<File> filesToDelete;
  const DeleteConfirmationScreen(
      {super.key, required this.filesToDelete});

  @override
  State<DeleteConfirmationScreen> createState() =>
      _DeleteConfirmationScreenState();
}

class _DeleteConfirmationScreenState
    extends State<DeleteConfirmationScreen> {
  late List<bool> selected;

  @override
  void initState() {
    super.initState();
    selected = List.filled(widget.filesToDelete.length, true);
  }

  int get totalSelectedBytes {
    int total = 0;
    for (int i = 0; i < widget.filesToDelete.length; i++) {
      if (selected[i]) {
        try {
          total += widget.filesToDelete[i].lengthSync();
        } catch (_) {}
      }
    }
    return total;
  }

  void deleteFiles() async {
    int deletedCount = 0;
    int deletedBytes = 0;

    for (int i = 0; i < widget.filesToDelete.length; i++) {
      if (selected[i]) {
        try {
          final int fileSize = widget.filesToDelete[i].lengthSync();
          await widget.filesToDelete[i].delete();
          deletedCount++;
          deletedBytes += fileSize;
        } catch (e) {
          debugPrint("Could not delete: ${widget.filesToDelete[i].path}");
        }
      }
    }

    if (deletedBytes > 0) {
      await DeletionStats.recordDeletion(deletedBytes);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              '$deletedCount files deleted (${DeletionStats.formatBytes(deletedBytes)})!'),
        ),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final int selectedSize = totalSelectedBytes;

    return Scaffold(
      appBar: AppBar(title: const Text('Confirm Deletion')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                const Text(
                  'Uncheck any file you want to keep.',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Text(
                  'Selected size: ${DeletionStats.formatBytes(selectedSize)}',
                  style: const TextStyle(
                    fontSize: 15,
                    color: Colors.red,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: widget.filesToDelete.length,
              itemBuilder: (context, index) {
                final file = widget.filesToDelete[index];
                final ext = p.extension(file.path).toLowerCase();

                Widget leadingWidget;
                if (ext == '.jpg' ||
                    ext == '.jpeg' ||
                    ext == '.png' ||
                    ext == '.gif' ||
                    ext == '.webp') {
                  leadingWidget = ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(file,
                        width: 45,
                        height: 45,
                        fit: BoxFit.cover,
                        errorBuilder: (c, e, s) => const Icon(
                            Icons.broken_image,
                            color: Colors.grey)),
                  );
                } else if (ext == '.mp4' ||
                    ext == '.mkv' ||
                    ext == '.avi') {
                  leadingWidget = const Icon(Icons.video_file,
                      size: 40, color: Colors.redAccent);
                } else if (ext == '.mp3' || ext == '.wav') {
                  leadingWidget = const Icon(Icons.audio_file,
                      size: 40, color: Colors.orangeAccent);
                } else if (ext == '.pdf') {
                  leadingWidget = const Icon(Icons.picture_as_pdf,
                      size: 40, color: Colors.red);
                } else {
                  leadingWidget = const Icon(Icons.insert_drive_file,
                      size: 40, color: Colors.blue);
                }

                return CheckboxListTile(
                  onChanged: (bool? value) {
                    setState(() {
                      selected[index] = value ?? false;
                    });
                  },
                  secondary: InkWell(
                    onTap: () {
                      OpenFilex.open(file.path);
                    },
                    child: leadingWidget,
                  ),
                  title: InkWell(
                    onTap: () {
                      OpenFilex.open(file.path);
                    },
                    child: Text(
                      file.path.split('/').last,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  subtitle: Text(
                    file.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: selected[index],
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red),
                onPressed: deleteFiles,
                child: Text(
                  'Delete Selected (${DeletionStats.formatBytes(selectedSize)})',
                  style: const TextStyle(fontSize: 16, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
