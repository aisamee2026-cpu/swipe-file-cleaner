import 'dart:io';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:open_filex/open_filex.dart';
import 'main.dart';

class WhatsAppScreen extends StatefulWidget {
  const WhatsAppScreen({super.key});

  @override
  State<WhatsAppScreen> createState() => _WhatsAppScreenState();
}

class _WhatsAppScreenState extends State<WhatsAppScreen> {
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
    keptFiles = (prefs?.getStringList('wa_kept_files') ?? []).toSet();
    requestPermissionsAndLoadFiles();
  }

  Future<void> _saveKeptFile(String path) async {
    keptFiles.add(path);
    await prefs?.setStringList('wa_kept_files', keptFiles.toList());
  }

  Future<void> _removeKeptFile(String path) async {
    keptFiles.remove(path);
    await prefs?.setStringList('wa_kept_files', keptFiles.toList());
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

      // WhatsApp Media ফোল্ডারের সম্ভাব্য semua পাথ
      final List<String> mediaDirs = [
        '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/',
        '/storage/emulated/0/WhatsApp/Media/',
      ];

      for (String dirPath in mediaDirs) {
        Directory dir = Directory(dirPath);
        if (await dir.exists()) {
          await _scanDirectorySafely(dir, allFiles);
        }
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
      debugPrint("WhatsApp file loading error: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error reading WhatsApp files: $e')),
        );
      }
    }
  }

  Future<void> _scanDirectorySafely(Directory dir, List<File> allFiles) async {
    try {
      final List<FileSystemEntity> entities =
          await dir.list(followLinks: false).toList();

      for (var entity in entities) {
        final String name = p.basename(entity.path);
        // লুকানো ফাইল/ফোল্ডার (যেমন .nomedia, .trashed) বাদ দিন
        if (name.startsWith('.')) continue;

        if (entity is File) {
          if (!keptFiles.contains(entity.path)) {
            allFiles.add(entity);
          }
        } else if (entity is Directory) {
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
        content:
            const Text('This app needs "All Files Access" permission.'),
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
    if (currentIndex >= randomFiles.length) return;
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
            SnackBar(
                content:
                    Text('Could not open file: ${result.message}')),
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
      return ConstrainedBox(
        constraints: const BoxConstraints(
          maxHeight: 220,
          maxWidth: double.infinity,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.file(
            file,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return const Icon(Icons.broken_image,
                  size: 80, color: Colors.grey);
            },
          ),
        ),
      );
    } else if (mimeType.startsWith('video/') ||
        ext == '.mp4' ||
        ext == '.mkv' ||
        ext == '.avi' ||
        ext == '.3gp') {
      return const Icon(Icons.video_file,
          size: 80, color: Colors.redAccent);
    } else if (mimeType.startsWith('audio/') ||
        ext == '.mp3' ||
        ext == '.wav' ||
        ext == '.opus' ||
        ext == '.m4a' ||
        ext == '.aac' ||
        ext == '.ogg') {
      return const Icon(Icons.audio_file,
          size: 80, color: Colors.orangeAccent);
    } else if (mimeType == 'application/pdf' || ext == '.pdf') {
      return const Icon(Icons.picture_as_pdf,
          size: 80, color: Colors.red);
    } else if (ext == '.zip' || ext == '.rar' || ext == '.7z') {
      return const Icon(Icons.folder_zip,
          size: 80, color: Colors.brown);
    } else if (mimeType.startsWith('text/') || ext == '.txt') {
      return const Icon(Icons.text_snippet,
          size: 80, color: Colors.blueGrey);
    } else if (ext == '.apk') {
      return const Icon(Icons.android, size: 80, color: Colors.green);
    } else {
      return const Icon(Icons.insert_drive_file,
          size: 80, color: Colors.blue);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WhatsApp Cleaner'),
        backgroundColor: Colors.green[700],
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.folder_special, color: Colors.white),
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
            icon: const Icon(Icons.delete_forever, color: Colors.white),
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
                      content: Text(
                          'No WhatsApp files selected for deletion.')),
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
                        'No WhatsApp media files found or permission denied.',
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
                          const Text('All WhatsApp files reviewed!',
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
                          backgroundColor: Colors.grey[300],
                          valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.green[700]!),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(8.0),
                          child: Text(
                            '${currentIndex + 1} / ${randomFiles.length}',
                            style: const TextStyle(
                                fontSize: 14, color: Colors.grey),
                          ),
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
                                if (direction ==
                                    DismissDirection.endToStart) {
                                  handleAction('delete');
                                } else {
                                  handleAction('keep');
                                }
                              },
                              child: Card(
                                elevation: 4,
                                child: Center(
                                  child: SingleChildScrollView(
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
                                          icon:
                                              const Icon(Icons.open_in_new),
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
                            mainAxisAlignment:
                                MainAxisAlignment.spaceEvenly,
                            children: [
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  FloatingActionButton(
                                    heroTag: 'wa_keep',
                                    backgroundColor: Colors.green,
                                    onPressed: () =>
                                        handleAction('keep'),
                                    child: const Icon(Icons.check,
                                        color: Colors.white),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text('রাখুন',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold)),
                                ],
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  FloatingActionButton(
                                    heroTag: 'wa_skip',
                                    backgroundColor: Colors.grey,
                                    onPressed: () =>
                                        handleAction('skip'),
                                    child: const Icon(Icons.skip_next,
                                        color: Colors.white),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text('স্কিপ',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold)),
                                ],
                              ),
                              Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  FloatingActionButton(
                                    heroTag: 'wa_delete',
                                    backgroundColor: Colors.red,
                                    onPressed: () =>
                                        handleAction('delete'),
                                    child: const Icon(Icons.delete,
                                        color: Colors.white),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text('মুছুন',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
    );
  }
}
