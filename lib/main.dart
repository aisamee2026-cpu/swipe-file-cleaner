import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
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

  @override
  void initState() {
    super.initState();
    requestPermissionsAndLoadFiles();
  }

  // পারমিশন চাওয়া এবং ফাইল লোড করা
  Future<void> requestPermissionsAndLoadFiles() async {
    setState(() {
      isLoading = true;
    });

    // অ্যান্ড্রয়েড ১১+ এর জন্য All Files Access পারমিশন
    var status = await Permission.manageExternalStorage.status;
    if (!status.isGranted) {
      await Permission.manageExternalStorage.request();
    }

    if (await Permission.manageExternalStorage.isGranted) {
      await loadRandomFiles();
    } else {
      // যদি পারমিশন না পায়, তবে file_picker দিয়ে ফোল্ডার সিলেক্ট করতে বলবে
      setState(() {
        isLoading = false;
      });
      _showPermissionDialog();
    }
  }

  // ফোনের স্টোরেজ থেকে ২০টা র‍্যান্ডম ফাইল বের করা
  Future<void> loadRandomFiles() async {
    try {
      // এখানে সরাসরি স্টোরেজ স্ক্যান করার জন্য path_provider বা সরাসরি ফোল্ডার লিস্ট ব্যবহার করা যায়
      // তবে ফাইলগুলো ফিল্টার করার জন্য নিচের লজিক ব্যবহার করা হলো:
      List<File> allFiles = [];
      
      // সিস্টেম ফোল্ডার বাদে অন্যান্য ফোল্ডার চেক করা (যেমন: Download, DCIM)
      // সরাসরি ExternalStorageDirectory এক্সেস করা হচ্ছে
      Directory externalDir = Directory('/storage/emulated/0/');
      if (await externalDir.exists()) {
        // বড় ফাইল বা নির্দিষ্ট ফোল্ডার ফিল্টার করা
        // আপাতত পুরো ফোনের ফাইল স্ক্যান করা হচ্ছে (রিকার্সিভলি)
        await for (FileSystemEntity entity in externalDir.list(recursive: true, followLinks: false)) {
          if (entity is File) {
            // সিস্টেম ফোল্ডার বাদ দেওয়া হচ্ছে
            String path = entity.path.toLowerCase();
            if (!path.contains('/android/') && 
                !path.contains('/data/') && 
                !path.contains('/obb/')) {
              allFiles.add(entity);
            }
          }
        }
      }

      allFiles.shuffle(); // র‍্যান্ডমলি সাজানো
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
    }
  }

  // পারমিশন না পেলে ডায়ালগ দেখানো
  void _showPermissionDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Permission Required'),
        content: const Text('This app needs All Files Access permission to scan and delete files.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              openAppSettings();
              Navigator.pop(context);
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  // সোয়াইপ করার লজিক
  void onSwipe(bool isDelete) {
    if (isDelete) {
      deleteList.add(randomFiles[currentIndex]);
    }
    setState(() {
      currentIndex++;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Swipe File Cleaner'),
        actions: [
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
                  // ফিরে এলে আবার নতুন ফাইল লোড করবে
                  requestPermissionsAndLoadFiles();
                });
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('No files selected for deletion.')),
                );
              }
            },
          ),
        ],
      ),
      body: isLoading
          ? const Center(child: CircularProgressIndicator())
          : currentIndex >= randomFiles.length
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('All files reviewed!', style: TextStyle(fontSize: 20)),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => DeleteConfirmationScreen(
                                filesToDelete: deleteList,
                              ),
                            ),
                          );
                        },
                        child: Text('Review & Delete (${deleteList.length})'),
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
                            child: const Icon(Icons.keep, color: Colors.white, size: 40),
                          ),
                          secondaryBackground: Container(
                            color: Colors.red,
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            child: const Icon(Icons.delete, color: Colors.white, size: 40),
                          ),
                          onDismissed: (direction) {
                            if (direction == DismissDirection.endToStart) {
                              onSwipe(true); // ডিলিট
                            } else {
                              onSwipe(false); // রাখা
                            }
                          },
                          child: Card(
                            elevation: 4,
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.all(20.0),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(Icons.insert_drive_file, size: 80, color: Colors.blue),
                                    const SizedBox(height: 20),
                                    Text(
                                      randomFiles[currentIndex].path.split('/').last,
                                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 10),
                                    Text(
                                      randomFiles[currentIndex].path,
                                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                                      textAlign: TextAlign.center,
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
                          IconButton(
                            iconSize: 50,
                            icon: const Icon(Icons.close, color: Colors.green),
                            onPressed: () => onSwipe(false),
                          ),
                          IconButton(
                            iconSize: 50,
                            icon: const Icon(Icons.delete, color: Colors.red),
                            onPressed: () => onSwipe(true),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }
}

// ডিলিট কনফার্মেশন স্ক্রিন (এখানে আনসিলেক্ট করা যাবে)
class DeleteConfirmationScreen extends StatefulWidget {
  final List<File> filesToDelete;
  const DeleteConfirmationScreen({super.key, required this.filesToDelete});

  @override
  State<DeleteConfirmationScreen> createState() => _DeleteConfirmationScreenState();
}

class _DeleteConfirmationScreenState extends State<DeleteConfirmationScreen> {
  late List<bool> selected;

  @override
  void initState() {
    super.initState();
    selected = List.filled(widget.filesToDelete.length, true);
  }

  void deleteFiles() async {
    int deletedCount = 0;
    for (int i = 0; i < widget.filesToDelete.length; i++) {
      if (selected[i]) {
        try {
          await widget.filesToDelete[i].delete();
          deletedCount++;
        } catch (e) {
          debugPrint("Could not delete: ${widget.filesToDelete[i].path}");
        }
      }
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$deletedCount files deleted successfully!')),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Confirm Deletion'),
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text(
              'Uncheck any file you want to keep.',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: widget.filesToDelete.length,
              itemBuilder: (context, index) {
                return CheckboxListTile(
                  title: Text(
                    widget.filesToDelete[index].path.split('/').last,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    widget.filesToDelete[index].path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12),
                  ),
                  value: selected[index],
                  onChanged: (bool? value) {
                    setState(() {
                      selected[index] = value ?? false;
                    });
                  },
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
                style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                onPressed: deleteFiles,
                child: const Text(
                  'Delete Selected Files',
                  style: TextStyle(fontSize: 18, color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
