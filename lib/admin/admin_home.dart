import 'package:flutter/material.dart';
import 'jobs_screen.dart';
import 'applications_screen.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _selectedIndex = 0;

  final _pages = [const JobsScreen(), const ApplicationsScreen()];

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _isAdmin = false;
  bool _checkingAdmin = false;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      _checkAdminAndRefresh(user.uid);
    }
  }

  Future<void> _checkAdminAndRefresh(String uid) async {
    if (!mounted) return;
    setState(() => _checkingAdmin = true);
    try {
      final doc = await FirebaseFirestore.instance
          .collection('admins')
          .doc(uid)
          .get();
      if (!mounted) return;
      setState(() => _isAdmin = doc.exists);
    } catch (e) {
      if (mounted) setState(() => _isAdmin = false);
    } finally {
      if (mounted) setState(() => _checkingAdmin = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AppMobie Admin'),
        actions: [
          if (user == null) ...[
            TextButton.icon(
              onPressed: _showSignInDialog,
              icon: const Icon(Icons.login, color: Colors.white),
              label: const Text(
                'Sign in',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ] else ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(child: Text(user.email ?? '')),
            ),
            IconButton(
              icon: const Icon(Icons.logout),
              onPressed: () async {
                await FirebaseAuth.instance.signOut();
                setState(() {
                  _isAdmin = false;
                });
              },
              tooltip: 'Sign out',
            ),
          ],
        ],
      ),
      body: Builder(
        builder: (context) {
          if (user == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Bạn chưa đăng nhập.',
                    style: TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _showSignInDialog,
                    icon: const Icon(Icons.login),
                    label: const Text('Đăng nhập quản trị'),
                  ),
                ],
              ),
            );
          }

          if (_checkingAdmin) {
            return const Center(child: CircularProgressIndicator());
          }

          if (!_isAdmin) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Bạn không có quyền truy cập quản trị.',
                    style: TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: () async =>
                        await _checkAdminAndRefresh(user.uid),
                    child: const Text('Kiểm tra lại quyền'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () async {
                      await FirebaseAuth.instance.signOut();
                      setState(() => _isAdmin = false);
                    },
                    child: const Text('Đăng xuất'),
                  ),
                  const SizedBox(height: 12),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 24.0),
                    child: Text(
                      'Hướng dẫn: Tạo user trong Firebase Authentication, sau đó vào Firestore tạo document tại `admins/{uid}` để cấp quyền quản trị.\nBạn có thể thêm field `email` để ghi chú.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            );
          }

          return _pages[_selectedIndex];
        },
      ),
      bottomNavigationBar: _isAdmin
          ? BottomNavigationBar(
              currentIndex: _selectedIndex,
              onTap: (i) => setState(() => _selectedIndex = i),
              items: const [
                BottomNavigationBarItem(icon: Icon(Icons.work), label: 'Jobs'),
                BottomNavigationBarItem(
                  icon: Icon(Icons.mail),
                  label: 'Applications',
                ),
              ],
            )
          : null,
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showSignInDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Admin Sign in'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _emailController,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
            ),
            TextField(
              controller: _passwordController,
              decoration: const InputDecoration(labelText: 'Password'),
              obscureText: true,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              final email = _emailController.text.trim();
              final password = _passwordController.text;
              try {
                final cred = await FirebaseAuth.instance
                    .signInWithEmailAndPassword(
                      email: email,
                      password: password,
                    );
                Navigator.of(context).pop();
                await _checkAdminAndRefresh(cred.user!.uid);
                if (!_isAdmin) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Tài khoản chưa được cấp quyền quản trị'),
                    ),
                  );
                } else {
                  setState(() {});
                }
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Đăng nhập thất bại: $e')),
                );
              }
            },
            child: const Text('Sign in'),
          ),
        ],
      ),
    );
  }
}
