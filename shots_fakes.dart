import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';

/// Only used to take store pictures: made-up data, no internet, no real account.
FirebaseFirestore fakeDb = FakeFirebaseFirestore();
FirebaseAuth fakeAuth = MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'sam', email: 'sam@example.com', displayName: 'Sam'));

final DateTime _real0 = DateTime.now();
DateTime fakeNow() => DateTime(2027, 1, 15, 18, 40).add(DateTime.now().difference(_real0));
