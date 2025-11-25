import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'firebase_options.dart'; 

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const PersonalNotesApp());
}

class PersonalNotesApp extends StatelessWidget {
  const PersonalNotesApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Personal Notes',
      theme: ThemeData(
        primarySwatch: Colors.teal,
      ),
      home: const NotesHomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class NotesHomePage extends StatefulWidget {
  const NotesHomePage({super.key});

  @override
  State<NotesHomePage> createState() => _NotesHomePageState();
}

class _NotesHomePageState extends State<NotesHomePage> {
  final CollectionReference<Map<String, dynamic>> notesRef =
      FirebaseFirestore.instance.collection('notes').withConverter<Map<String, dynamic>>(
            fromFirestore: (snap, _) => snap.data() ?? <String, dynamic>{},
            toFirestore: (value, _) => value,
          );

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // Show add / edit dialog
  Future<void> _showAddEditDialog({DocumentSnapshot<Map<String, dynamic>>? doc}) async {
    final isEdit = doc != null;
    final titleCtrl = TextEditingController(text: isEdit ? (doc.data()?['title'] ?? '') : '');
    final contentCtrl = TextEditingController(text: isEdit ? (doc.data()?['content'] ?? '') : '');

    await showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(isEdit ? 'Edit Catatan' : 'Tambah Catatan'),
        content: SingleChildScrollView(
          child: Column(
            children: [
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: contentCtrl,
                decoration: const InputDecoration(labelText: 'Content'),
                maxLines: 6,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () async {
              final title = titleCtrl.text.trim();
              final content = contentCtrl.text.trim();
              if (title.isEmpty && content.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Isi title atau content terlebih dahulu')),
                );
                return;
              }

              if (isEdit) {
                await notesRef.doc(doc!.id).set({
                  'title': title,
                  'content': content,
                  'isComplete': doc.data()?['isComplete'] ?? false,
                  'timestamp': FieldValue.serverTimestamp(),
                });
              } else {
                await notesRef.add({
                  'title': title,
                  'content': content,
                  'isComplete': false,
                  'timestamp': FieldValue.serverTimestamp(),
                });
              }

              Navigator.of(context).pop();
            },
            child: Text(isEdit ? 'Simpan' : 'Tambah'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDelete(String docId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Konfirmasi Hapus'),
        content: const Text('Yakin ingin menghapus catatan ini?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          ElevatedButton(onPressed: () => Navigator.pop(context, true), child: const Text('Hapus')),
        ],
      ),
    );

    if (ok == true) {
      await notesRef.doc(docId).delete();
    }
  }

  Future<void> _toggleComplete(String docId, bool current) async {
    await notesRef.doc(docId).set({
      'isComplete': !current,
      'timestamp': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  bool _matchesQuery(Map<String, dynamic> data) {
    if (_searchQuery.trim().isEmpty) return true;
    final q = _searchQuery.toLowerCase();
    final title = (data['title'] ?? '').toString().toLowerCase();
    final content = (data['content'] ?? '').toString().toLowerCase();
    return title.contains(q) || content.contains(q);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Widget _buildList() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('notes')
          .orderBy('timestamp', descending: true)
          .snapshots(),
      builder: (context, snap) {
        if (snap.hasError) return Center(child: Text('Error: ${snap.error}'));
        if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());

        final docs = snap.data?.docs ?? [];
        final filtered = docs.where((d) => _matchesQuery(d.data())).toList();

        if (filtered.isEmpty) {
          return const Center(child: Text('Belum ada catatan.'));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(12),
          itemCount: filtered.length,
          itemBuilder: (context, idx) {
            final doc = filtered[idx];
            final data = doc.data();
            final title = (data['title'] ?? '') as String;
            final content = (data['content'] ?? '') as String;
            final isComplete = (data['isComplete'] ?? false) as bool;
            final ts = data['timestamp'];
            String timeStr = '';
            if (ts is Timestamp) {
              final d = ts.toDate();
              timeStr = '${d.day}/${d.month}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
            }

            return Card(
              elevation: 2,
              margin: const EdgeInsets.symmetric(vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                leading: IconButton(
                  icon: isComplete ? const Icon(Icons.check_circle, color: Colors.green) : const Icon(Icons.radio_button_unchecked),
                  onPressed: () => _toggleComplete(doc.id, isComplete),
                  tooltip: isComplete ? 'Tandai Belum Selesai' : 'Tandai Selesai',
                ),
                title: Text(
                  title.isEmpty ? '(No title)' : title,
                  style: TextStyle(
                    decoration: isComplete ? TextDecoration.lineThrough : null,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 6),
                    Text(
                      content.isEmpty ? '-' : (content.length > 120 ? '${content.substring(0, 120)}...' : content),
                      style: TextStyle(decoration: isComplete ? TextDecoration.lineThrough : null),
                    ),
                    if (timeStr.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(timeStr, style: const TextStyle(fontSize: 12)),
                    ],
                  ],
                ),
                trailing: PopupMenuButton<String>(
                  onSelected: (value) async {
                    if (value == 'edit') {
                      await _showAddEditDialog(doc: doc);
                    } else if (value == 'delete') {
                      await _confirmDelete(doc.id);
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit), title: Text('Edit'))),
                    const PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete), title: Text('Hapus'))),
                  ],
                ),
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
                    ),
                    builder: (_) => Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(title.isEmpty ? '(No title)' : title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit),
                                onPressed: () {
                                  Navigator.pop(context);
                                  _showAddEditDialog(doc: doc);
                                },
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(content.isEmpty ? '-' : content),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton.icon(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close), label: const Text('Tutup')),
                            ],
                          )
                        ],
                      ),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSearchBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _searchQuery = v),
        decoration: InputDecoration(
          hintText: 'Search notes by title or content...',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Personal Notes'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => _showAddEditDialog(),
            tooltip: 'Tambah Catatan',
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(72),
          child: _buildSearchBar(),
        ),
      ),
      body: _buildList(),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddEditDialog(),
        child: const Icon(Icons.add),
      ),
    );
  }
}
