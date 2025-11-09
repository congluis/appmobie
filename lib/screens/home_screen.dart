import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/job.dart';
import '../widgets/quickaction.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  User? user;
  bool _uploading = false;
  late final StreamSubscription<User?> _userSub;

  // pagination
  final int _pageSize = 7; // mỗi trang 7 job
  int _currentPage = 0;
  bool _isLoadingPage = false;
  bool _hasMore = true;
  final List<List<Job>> _cachedPages = [];
  final List<DocumentSnapshot<Object?>?> _pageLastDocs = [];

  // scroll control: để điều hướng khi đổi trang (không bị cuộn sâu)
  final ScrollController _mainScrollCtrl = ScrollController();
  final GlobalKey _jobsSectionKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    user = FirebaseAuth.instance.currentUser;
    _userSub = FirebaseAuth.instance.userChanges().listen(
      (u) {
        if (!mounted) return;
        setState(() => user = u);
      },
      onError: (e, st) {
        debugPrint('userChanges error: $e\n$st');
      },
    );

    // load first page
    _loadPage(0);
  }

  @override
  void dispose() {
    _userSub.cancel();
    _mainScrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _editDisplayName() async {
    final ctrl = TextEditingController(text: user?.displayName ?? '');
    final res = await showDialog<String?>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Đổi tên hiển thị'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(hintText: 'Tên của bạn'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );

    if (res != null && res.isNotEmpty) {
      try {
        await user?.updateDisplayName(res);
        await user?.reload();
        setState(() => user = FirebaseAuth.instance.currentUser);
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Lỗi cập nhật tên: $e')));
      }
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 80,
    );
    if (picked == null) return;
    final uid = user?.uid;
    if (uid == null) return;

    setState(() => _uploading = true);
    try {
      final file = File(picked.path);
      final ref = FirebaseStorage.instance.ref().child('avatars/$uid.jpg');
      await ref.putFile(file);
      final url = await ref.getDownloadURL();
      await user?.updatePhotoURL(url);
      await user?.reload();
      setState(() => user = FirebaseAuth.instance.currentUser);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã cập nhật ảnh đại diện')),
        );
    } catch (e) {
      debugPrint('Upload avatar error: $e');
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Không thể tải lên ảnh.')));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _showAddJobDialog() async {
    final companyCtrl = TextEditingController();
    final jobCtrl = TextEditingController();
    final locationCtrl = TextEditingController();
    final salaryCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Thêm việc làm'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: companyCtrl,
                decoration: const InputDecoration(labelText: 'Công ty'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: jobCtrl,
                decoration: const InputDecoration(labelText: 'Vị trí / Job'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: locationCtrl,
                decoration: const InputDecoration(labelText: 'Địa điểm'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: salaryCtrl,
                decoration: const InputDecoration(labelText: 'Lương'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Huỷ'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Thêm'),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      await FirebaseFirestore.instance.collection('JobCareers').add({
        'Company': companyCtrl.text.trim(),
        'Job': jobCtrl.text.trim(),
        'Location': locationCtrl.text.trim(),
        'Salary': salaryCtrl.text.trim(),
        'createdAt': FieldValue.serverTimestamp(),
        'ownerId': FirebaseAuth.instance.currentUser?.uid,
      });
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Đã thêm việc làm')));

      // clear cache and reload first page to show new item
      _clearCacheAndReload();
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Lỗi lưu việc làm: $e')));
    }
  }

  void _showJobDetail(Job job) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(job.title.isNotEmpty ? job.title : '(Không tiêu đề)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Công ty: ${job.company}'),
            const SizedBox(height: 8),
            Text('Địa điểm: ${job.location}'),
            const SizedBox(height: 8),
            Text('Mức lương: ${job.salary}'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  // pagination
  Future<void> _loadPage(int pageIndex) async {
    if (_isLoadingPage) return;
    if (pageIndex < 0) return;
    if (pageIndex < _cachedPages.length) {
      setState(() => _currentPage = pageIndex);
      // cuộn lên đầu danh sách jobs sau khi đã set state
      _scrollToJobsTop();
      return;
    }

    setState(() => _isLoadingPage = true);
    try {
      Query<Map<String, dynamic>> q = FirebaseFirestore.instance
          .collection('JobCareers')
          .orderBy('createdAt', descending: true)
          .limit(_pageSize);

      if (pageIndex > 0) {
        if (_pageLastDocs.length >= pageIndex &&
            _pageLastDocs[pageIndex - 1] != null) {
          q = q.startAfterDocument(_pageLastDocs[pageIndex - 1]!);
        } else {
          setState(() => _isLoadingPage = false);
          return;
        }
      }

      final snap = await q.get();
      final docs = snap.docs;
      final jobs = docs.map((d) {
        final data = d.data();
        return Job.fromMap(d.id, data);
      }).toList();

      _cachedPages.add(jobs);
      _pageLastDocs.add(docs.isNotEmpty ? docs.last : null);
      _hasMore = docs.length == _pageSize;
      setState(() => _currentPage = pageIndex);

      // khi trang mới load xong, cuộn lên phần danh sách
      _scrollToJobsTop();
    } catch (e) {
      debugPrint('Load page error: $e');
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Lỗi tải trang: $e')));
    } finally {
      if (mounted) setState(() => _isLoadingPage = false);
    }
  }

  void _goNext() {
    if (_currentPage < _cachedPages.length - 1) {
      setState(() => _currentPage += 1);
      _scrollToJobsTop();
    } else if (_hasMore && !_isLoadingPage) {
      _loadPage(_currentPage + 1);
    }
  }

  void _goPrev() {
    if (_currentPage > 0) {
      setState(() => _currentPage -= 1);
      _scrollToJobsTop();
    }
  }

  void _clearCacheAndReload() {
    _cachedPages.clear();
    _pageLastDocs.clear();
    _hasMore = true;
    _currentPage = 0;
    _loadPage(0);
  }

  // cuộn để phần danh sách job hiển thị đầu (tránh bị cuộn sâu)
  void _scrollToJobsTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final jobsCtx = _jobsSectionKey.currentContext;
      if (jobsCtx == null) {
        // fallback: scroll to top
        if (_mainScrollCtrl.hasClients)
          _mainScrollCtrl.animateTo(
            0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        return;
      }
      final box = jobsCtx.findRenderObject() as RenderBox?;
      if (box == null || !_mainScrollCtrl.hasClients) {
        if (_mainScrollCtrl.hasClients)
          _mainScrollCtrl.animateTo(
            0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        return;
      }

      // position of jobs section relative to the screen
      final yGlobal = box.localToGlobal(Offset.zero).dy;
      // current scroll offset
      final currentOffset = _mainScrollCtrl.offset;
      // approximate top toolbar/padding height to avoid hiding under status/toolbars
      final topPadding = MediaQuery.of(context).padding.top + kToolbarHeight;
      // target scroll offset so jobs section appears near top (with small margin)
      final target = (currentOffset + yGlobal - topPadding - 12).clamp(
        0.0,
        _mainScrollCtrl.position.maxScrollExtent,
      );

      _mainScrollCtrl.animateTo(
        target,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    });
  }

  Widget _buildHeader(BuildContext context) {
    final email = user?.email ?? '';
    final displayName = user?.displayName;
    final avatarUrl = user?.photoURL;

    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.primaryContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                GestureDetector(
                  onTap: _pickAndUploadAvatar,
                  child: CircleAvatar(
                    radius: 36,
                    backgroundImage: avatarUrl != null
                        ? NetworkImage(avatarUrl)
                        : null,
                    child: avatarUrl == null
                        ? Text(
                            (email.isNotEmpty ? email[0] : 'U').toUpperCase(),
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                            ),
                          )
                        : null,
                  ),
                ),
                if (_uploading)
                  const Padding(
                    padding: EdgeInsets.only(right: 4, bottom: 4),
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Material(
                      color: Theme.of(context).colorScheme.surface,
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _pickAndUploadAvatar,
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(Icons.camera_alt, size: 18),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Xin chào 👋',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          displayName ?? email,
                          style: Theme.of(context).textTheme.titleLarge,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit, size: 20),
                        onPressed: _editDisplayName,
                        tooltip: 'Đổi tên',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tính năng nhanh', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: const [
            QuickAction(icon: Icons.note_alt_outlined, label: 'Ghi chú'),
            QuickAction(icon: Icons.photo_library_outlined, label: 'Thư viện'),
            QuickAction(icon: Icons.notifications_none, label: 'Thông báo'),
            QuickAction(icon: Icons.analytics_outlined, label: 'Thống kê'),
          ],
        ),
      ],
    );
  }

  Widget _buildJobsList() {
    final currentJobs = _cachedPages.isNotEmpty
        ? _cachedPages[_currentPage]
        : <Job>[];

    return Column(
      key: _jobsSectionKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Việc làm', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        if (_isLoadingPage && _cachedPages.isEmpty)
          const Center(child: CircularProgressIndicator()),
        if (!_isLoadingPage && _cachedPages.isEmpty)
          const Text('Chưa có việc làm'),
        Column(
          children: currentJobs.map((job) {
            return Card(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  child: Text(job.company.isNotEmpty ? job.company[0] : 'C'),
                ),
                title: Text(
                  job.title.isNotEmpty ? job.title : '(Không tiêu đề)',
                ),
                subtitle: Text(
                  job.location.isNotEmpty ? job.location : 'Mô tả ngắn gọn...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(
                  job.salary,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                onTap: () => _showJobDetail(job),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            OutlinedButton(
              onPressed: _currentPage > 0 && !_isLoadingPage ? _goPrev : null,
              child: const Text('Trước'),
            ),
            const SizedBox(width: 12),
            Text('Trang ${_currentPage + 1}'),
            const SizedBox(width: 12),
            OutlinedButton(
              onPressed:
                  (!_isLoadingPage &&
                      (_currentPage < _cachedPages.length - 1 || _hasMore))
                  ? _goNext
                  : null,
              child: const Text('Tiếp'),
            ),
          ],
        ),
        if (_isLoadingPage)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: ListView(
        controller: _mainScrollCtrl,
        children: [
          _buildHeader(context),
          const SizedBox(height: 16),
          _buildQuickActions(),
          const SizedBox(height: 24),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Thêm việc (debug)'),
              onPressed: _showAddJobDialog,
            ),
          ),
          const SizedBox(height: 12),
          _buildJobsList(),
        ],
      ),
    );
  }
}
