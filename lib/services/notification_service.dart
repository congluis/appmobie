import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../app.dart';

class NotificationService {
  NotificationService._private();
  static final NotificationService instance = NotificationService._private();

  StreamSubscription<User?>? _authSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _notifSub;

  void start() {
    // Listen to auth changes and (re)subscribe to notifications for the user
    _authSub ??= FirebaseAuth.instance.authStateChanges().listen((user) {
      _notifSub?.cancel();
      _notifSub = null;
      if (user == null) return;
      final col = FirebaseFirestore.instance.collection('notifications');
      _notifSub = col
          .where('toUid', isEqualTo: user.uid)
          .where('read', isEqualTo: false)
          .orderBy('createdAt', descending: true)
          .snapshots()
          .listen((snap) async {
            for (final doc in snap.docChanges) {
              if (doc.type == DocumentChangeType.added) {
                final data = doc.doc.data();
                if (data == null) continue;
                _showInAppNotification(data, doc.doc.id);
              }
            }
          });
    });
  }

  void dispose() {
    _authSub?.cancel();
    _notifSub?.cancel();
  }

  Future<void> _showInAppNotification(
    Map<String, dynamic> data,
    String id,
  ) async {
    try {
      final ctx = navigatorKey.currentContext;
      if (ctx != null) {
        final title = data['title']?.toString() ?? 'Thông báo';
        final body = data['body']?.toString() ?? '';
        // Use ScaffoldMessenger to show a SnackBar
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(
            content: Text('$title\n$body'),
            duration: const Duration(seconds: 4),
          ),
        );
      }

      // Mark notification as read so it's not shown again
      await FirebaseFirestore.instance.collection('notifications').doc(id).set({
        'read': true,
      }, SetOptions(merge: true));
    } catch (e) {
      // ignore errors — avoid crashing the app due to notification UI
    }
  }
}

// Convenience accessor
NotificationService get notificationService => NotificationService.instance;
