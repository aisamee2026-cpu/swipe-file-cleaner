import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

void main() {
  runApp(const SwipeFileCleanerApp());
}

class SwipeFileCleanerApp extends StatelessWidget {
  const SwipeFileCleanerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Swipe File Cleaner',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.teal,
        useMaterial3: true,
      ),
      home: const CleanerHomePage(),
    );
  }
}

class CleanerHomePage extends StatefulWidget {
  const CleanerHomePage({super.key});

  @override
  State<CleanerHomePage> createState() => _CleanerHomePageState();
}

class _CleanerHomePageState extends State<CleanerHomePage> {
  final List<File> _files = [];
  final List<File> _pendingDelete = [];
  int _currentIndex = 0;
  String? _selectedFolderPath;
  bool _isLoading = false;

  bool _isProtectedPath(String path) {
    final normalized = path.replaceAll('\\', '/').toLowerCase();
    return normalized.contains('/storage/emulated/0/android') ||
        normalized.startsWith('/system') ||
        normalized.startsWith('/proc') ||
        normalized.startsWith('/dev');
  }

  Future<void> _requestPermissionAndPickFolder() async {
    final status = await Permission.manageExternalStorage.request();
    if (!status.isGranted) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('সব ফাইলে কাজ করতে All files access পারমিশন দিন।'),
        ),
      );
      await openAppSettings();
      return;
    }

    final folderPath = await FilePicker.platform.getDirectoryPath();
    if (folderPath == null) return;

    if (_isProtectedPath(folderPath)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('নিরাপত্তার স্বার্থে Android বা সিস্টেম ফোল্ডার ব্লক করা হয়েছে।'),
        ),
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _selectedFolderPath = folderPath;
      _files.clear();
      _pendingDelete.clear();
      _currentIndex = 0;
    });

    try {
      final dir = Directory(folderPath);
      final entities = dir.listSync(recursive: false, followLinks: false);
      final validFiles = entities
          .whereType<File>()
          .where((file) => !_isProtectedPath(file.path))
          .toList();

      setState(() {
        _files.addAll(validFiles);
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('ফোল্ডার পড়তে সমস্যা হয়েছে: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _onSwipeDecision(bool keepFile) {
    if (_currentIndex >= _files.length) return;
    final file = _files[_currentIndex];

    setState(() {
      if (!keepFile && !_pendingDelete.any((f) => f.path == file.path)) {
        _pendingDelete.add(file);
      }
      _currentIndex++;
    });
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Future<void> _openDeleteReviewSheet() async {
    if (_pendingDelete.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ডিলিট লিস্টে কোনো ফাইল নেই।')),
      );
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'ডিলিট করার আগে যাচাই করুন (${_pendingDelete.length}টি ফাইল)',
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(ctx).size.height * 0.5,
                      ),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _pendingDelete.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, index) {
                          final item = _pendingDelete[index];
                          final name = item.uri.pathSegments.last;
                          return ListTile(
                            dense: true,
                            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(item.path, maxLines: 2, overflow: TextOverflow.ellipsis),
                            trailing: IconButton(
                              icon: const Icon(Icons.close),
                              tooltip: 'বাদ দিন',
                              onPressed: () {
                                setModalState(() {
                                  _pendingDelete.removeAt(index);
                                });
                                setState(() {});
                              },
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.red.shade700,
                      ),
                      icon: const Icon(Icons.delete_forever),
                      label: Text('${_pendingDelete.length}টি ফাইল স্থায়ীভাবে মুছুন'),
                      onPressed: () async {
                        int deletedCount = 0;
                        final toRemove = List<File>.from(_pendingDelete);
                        for (final file in toRemove) {
                          if (_isProtectedPath(file.path)) continue;
                          try {
                            if (await file.exists()) {
                              await file.delete();
                              deletedCount++;
                              _files.removeWhere((f) => f.path == file.path);
                              _pendingDelete.removeWhere((f) => f.path == file.path);
                            }
                          } catch (_) {}
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (!mounted) return;
                        if (_currentIndex > _files.length) {
                          _currentIndex = _files.length;
                        }
                        setState(() {});
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('$deletedCountটি ফাইল মুছে ফেলা হয়েছে।')),
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasCurrentCard = _currentIndex < _files.length;
    final currentFile = hasCurrentCard ? _files[_currentIndex] : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Swipe File Cleaner'),
        actions: [
          TextButton.icon(
            onPressed: _openDeleteReviewSheet,
            icon: const Icon(Icons.delete_outline),
            label: Text('${_pendingDelete.length}'),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _requestPermissionAndPickFolder,
                icon: const Icon(Icons.folder_open),
                label: const Text('ফোল্ডার সিলেক্ট করুন'),
              ),
            ),
            if (_selectedFolderPath != null) ...[
              const SizedBox(height: 8),
              Text(
                'ফোল্ডার: $_selectedFolderPath',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 16),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _files.isEmpty
                      ? const Center(
                          child: Text('শুরু করতে একটি ফোল্ডার সিলেক্ট করুন।'),
                        )
                      : !hasCurrentCard
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('এই ফোল্ডারের সব ফাইল দেখা শেষ হয়েছে।'),
                                  const SizedBox(height: 12),
                                  FilledButton(
                                    onPressed: _openDeleteReviewSheet,
                                    child: Text('ডিলিট লিস্ট দেখুন (${_pendingDelete.length})'),
                                  ),
                                ],
                              ),
                            )
                          : _buildSwipeCard(currentFile!),
            ),
            if (hasCurrentCard) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _onSwipeDecision(false),
                      icon: const Icon(Icons.swipe_left),
                      label: const Text('ডিলিট লিস্টে রাখুন'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _onSwipeDecision(true),
                      icon: const Icon(Icons.swipe_right),
                      label: const Text('রাখুন'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSwipeCard(File file) {
    final fileName = file.uri.pathSegments.last;
    final lowerName = fileName.toLowerCase();
    final isImage = lowerName.endsWith('.jpg') ||
        lowerName.endsWith('.jpeg') ||
        lowerName.endsWith('.png') ||
        lowerName.endsWith('.webp');

    int fileBytes = 0;
    try {
      fileBytes = file.lengthSync();
    } catch (_) {}

    return Dismissible(
      key: ValueKey(file.path),
      onDismissed: (direction) {
        if (direction == DismissDirection.endToStart) {
          _onSwipeDecision(false);
        } else if (direction == DismissDirection.startToEnd) {
          _onSwipeDecision(true);
        }
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 24),
        color: Colors.green.shade600,
        child: const Icon(Icons.check, color: Colors.white, size: 32),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: Colors.red.shade600,
        child: const Icon(Icons.delete, color: Colors.white, size: 32),
      ),
      child: Card(
        elevation: 3,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${_currentIndex + 1} / ${_files.length}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 12),
              if (isImage)
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.file(
                      file,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const Icon(Icons.insert_drive_file, size: 72),
                    ),
                  ),
                )
              else
                const Expanded(
                  child: Center(
                    child: Icon(Icons.insert_drive_file, size: 84),
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                fileName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              Text('সাইজ: ${_formatSize(fileBytes)}'),
              const SizedBox(height: 6),
              Text(
                file.path,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              const Text('বামে সোয়াইপ = ডিলিট লিস্ট | ডানে সোয়াইপ = রাখুন'),
            ],
          ),
        ),
      ),
    );
  }
}
