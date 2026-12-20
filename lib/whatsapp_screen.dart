import 'dart:io';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

class WhatsAppScreen extends StatefulWidget {
  const WhatsAppScreen({super.key});

  @override
  State<WhatsAppScreen> createState() => _WhatsAppScreenState();
}

class _WhatsAppScreenState extends State<WhatsAppScreen> {
  List<File> _files = [];
  int _currentIndex = 0;
  bool _loading = true;
  int _deletedCount = 0;
  int _keptCount = 0;
  final Set<String> _keptFiles = {};

  final String _whatsappPath =
      '/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/';

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    if (!await Permission.manageExternalStorage.isGranted) {
      await Permission.manageExternalStorage.request();
    }
    await _scanFiles();
  }

  Future<void> _scanFiles() async {
    setState(() {
      _loading = true;
      _currentIndex = 0;
      _deletedCount = 0;
      _keptCount = 0;
    });

    try {
      final List<File> allFiles = [];
      final Directory mediaDir = Directory(_whatsappPath);

      if (await mediaDir.exists()) {
        await for (final entity in mediaDir.list(recursive: true)) {
          if (entity is File) {
            final String path = entity.path;
            if (_keptFiles.contains(path)) continue;
            final String ext = path.split('.').last.toLowerCase();
            const mediaExts = [
              'jpg', 'jpeg', 'png', 'mp4', '3gp', 'opus',
              'mp3', 'm4a', 'webp', 'gif', 'aac', 'ogg'
            ];
            if (mediaExts.contains(ext)) {
              allFiles.add(entity);
            }
          }
        }
      }

      allFiles.shuffle();

      setState(() {
        _files = allFiles.take(20).toList();
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('সমস্যা হয়েছে: $e')),
        );
      }
    }
  }

  void _keepCurrent() {
    if (_currentIndex >= _files.length) return;
    _keptFiles.add(_files[_currentIndex].path);
    setState(() {
      _keptCount++;
      _currentIndex++;
    });
  }

  void _deleteCurrent() {
    if (_currentIndex >= _files.length) return;
    try {
      _files[_currentIndex].deleteSync();
      _deletedCount++;
    } catch (_) {}
    setState(() {
      _currentIndex++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('WhatsApp Cleaner'),
        backgroundColor: Colors.green[700],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_files.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.info_outline, size: 64, color: Colors.grey),
              const SizedBox(height: 16),
              const Text(
                'কোনো WhatsApp মিডিয়া ফাইল পাওয়া যায়নি।',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _scanFiles,
                child: const Text('আবার খুঁজুন'),
              ),
            ],
          ),
        ),
      );
    }

    if (_currentIndex >= _files.length) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.check_circle, size: 64, color: Colors.green),
              const SizedBox(height: 16),
              const Text(
                'এই ব্যাচ শেষ!',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text('মুছে ফেলা হয়েছে: $_deletedCount'),
              Text('রাখা হয়েছে: $_keptCount'),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: _scanFiles,
                icon: const Icon(Icons.refresh),
                label: const Text('আরও ফাইল খুঁজুন'),
              ),
            ],
          ),
        ),
      );
    }

    final File current = _files[_currentIndex];
    final String fileName = current.path.split('/').last;
    final int sizeKb = (current.lengthSync() / 1024).round();

    return Column(
      children: [
        LinearProgressIndicator(
          value: (_currentIndex + 1) / _files.length,
          backgroundColor: Colors.grey[300],
          valueColor: AlwaysStoppedAnimation<Color>(Colors.green[700]!),
        ),
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: Text(
            '${_currentIndex + 1} / ${_files.length}',
            style: const TextStyle(fontSize: 14, color: Colors.grey),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              elevation: 6,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(_getIconForFile(fileName),
                          size: 80, color: Colors.green[700]),
                      const SizedBox(height: 20),
                      Text(
                        fileName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 10),
                      Text('$sizeKb KB'),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _actionButton(
                icon: Icons.delete,
                label: 'মুছুন',
                color: Colors.red,
                onTap: _deleteCurrent,
              ),
              _actionButton(
                icon: Icons.check,
                label: 'রাখুন',
                color: Colors.green,
                onTap: _keepCurrent,
              ),
            ],
          ),
        ),
      ],
    );
  }

  IconData _getIconForFile(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    if (['jpg', 'jpeg', 'png', 'webp', 'gif'].contains(ext)) {
      return Icons.image;
    } else if (['mp4', '3gp'].contains(ext)) {
      return Icons.videocam;
    } else if (['mp3', 'opus', 'm4a', 'aac', 'ogg'].contains(ext)) {
      return Icons.audiotrack;
    }
    return Icons.insert_drive_file;
  }

  Widget _actionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FloatingActionButton(
          onPressed: onTap,
          backgroundColor: color,
          heroTag: label,
          child: Icon(icon, color: Colors.white),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
      ],
    );
  }
}
