import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:swaiva_app/core/database/app_database.dart';
import 'package:swaiva_app/features/family/data/family_backend.dart';
import 'package:swaiva_app/features/family/data/family_local_store.dart';
import 'package:swaiva_app/features/family/domain/pair_code.dart';
import 'package:swaiva_app/features/family/domain/pairing_service.dart';

import '../../helpers/family_fakes.dart';

void main() {
  group('PairCode', () {
    test('32 random bytes as base64url; the invite id is its SHA-256 hex', () {
      final code = PairCode.generate(Random(1));
      expect(code, hasLength(43));
      expect(code, matches(RegExp(r'^[A-Za-z0-9_-]+$')));
      expect(PairCode.hash(code), matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(PairCode.generate(), isNot(PairCode.generate()));
    });

    test('QR text round-trips; anything else is rejected', () {
      final code = PairCode.generate();
      expect(PairCode.toUri(code), 'swaiva://pair?c=$code');
      expect(PairCode.parse(PairCode.toUri(code)), code);
      for (final bad in [
        null,
        '',
        'https://pair?c=$code',
        'swaiva://other?c=$code',
        'swaiva://pair?c=short',
        'swaiva://pair',
      ]) {
        expect(PairCode.parse(bad), isNull, reason: '$bad');
      }
    });
  });

  group('two phones pair by QR', () {
    late FakeFamilyCloud cloud;
    late AppDatabase dbA, dbB;
    late FamilyLocalStore storeA, storeB;
    late PairingService a, b;

    setUp(() {
      cloud = FakeFamilyCloud();
      dbA = AppDatabase.openInMemory();
      dbB = AppDatabase.openInMemory();
      storeA = FamilyLocalStore(dbA);
      storeB = FamilyLocalStore(dbB);
      a = PairingService(
        FakeFamilyBackend(cloud, 'uid-A'),
        storeA,
        now: () => cloud.now,
      );
      b = PairingService(
        FakeFamilyBackend(cloud, 'uid-B'),
        storeB,
        now: () => cloud.now,
      );
    });
    tearDown(() {
      dbA.dispose();
      dbB.dispose();
    });

    test('a fresh invite pairs both phones; no invite is left', () async {
      final invite = await a.createInvite();
      expect(cloud.invites.keys, [invite.hash]);
      expect(cloud.invites.keys.single, isNot(contains(invite.code)),
          reason: 'Firebase sees only the hash');
      expect(
        cloud.invites.values.single.expiresAt.difference(cloud.now),
        const Duration(minutes: 10),
      );

      final watched = FakeFamilyBackend(cloud, 'uid-A')
          .watchPair(invite.hash)
          .firstWhere((p) => p != null);
      final joined = await b.join(invite.qrData);
      final remote = (await watched)!;
      final pairA = await a.completeAsInviter(remote);

      expect(cloud.invites, isEmpty);
      expect(cloud.pairs[invite.hash]!.inviter, 'uid-A');
      expect(cloud.pairs[invite.hash]!.joiner, 'uid-B');
      expect(joined.peerUid, 'uid-A');
      expect(joined.role, PairRole.joiner);
      expect(pairA.peerUid, 'uid-B');
      expect(pairA.role, PairRole.inviter);
    });

    test('names stay on each phone', () async {
      final invite = await a.createInvite();
      await b.join(invite.qrData);
      storeB.setPeerName('Amma');
      expect(storeB.pair()!.displayName, 'Amma');
      expect(cloud.pairs.toString(), isNot(contains('Amma')));
    });

    test('used, cancelled, expired and own codes are invalid', () async {
      // Used.
      final used = await a.createInvite();
      await b.join(used.qrData);
      final c = PairingService(
        FakeFamilyBackend(cloud, 'uid-C'),
        FamilyLocalStore(AppDatabase.openInMemory()),
      );
      await expectLater(c.join(used.qrData), throwsA(isA<InviteInvalid>()));

      // Cancelled.
      await b.unpair();
      storeA.clearPair();
      final cancelled = await a.createInvite();
      await a.cancelInvite(cancelled);
      await expectLater(
        b.join(cancelled.qrData),
        throwsA(isA<InviteInvalid>()),
      );

      // Expired.
      final expired = await a.createInvite();
      cloud.now = cloud.now.add(const Duration(minutes: 11));
      await expectLater(b.join(expired.qrData), throwsA(isA<InviteInvalid>()));

      // Own.
      final own = await a.createInvite();
      await expectLater(a.join(own.qrData), throwsA(isA<InviteInvalid>()));

      // Not a Swaiva code at all.
      await expectLater(
        b.join('https://example.com'),
        throwsA(isA<InviteInvalid>()),
      );
    });

    test('one pair per phone', () async {
      final invite = await a.createInvite();
      await b.join(invite.qrData);
      await expectLater(b.createInvite(), throwsA(isA<AlreadyPaired>()));
    });

    test('unpairing on one phone clears both', () async {
      final invite = await a.createInvite();
      await b.join(invite.qrData);
      await a.completeAsInviter(cloud.pairs[invite.hash]!);

      await b.unpair();
      expect(storeB.pair(), isNull);
      expect(cloud.pairs, isEmpty);
      // Phone A sees the pair document gone and forgets it.
      final remote =
          await FakeFamilyBackend(cloud, 'uid-A').watchPair(invite.hash).first;
      expect(remote, isNull);
      expect(a.forgetIfGone(invite.hash), isTrue);
      expect(storeA.pair(), isNull);

      // And they can pair again with a new code.
      final again = await a.createInvite();
      await b.join(again.qrData);
      expect(storeB.pair()!.pairId, again.hash);
    });

    test('no account -> FamilyUnavailable', () async {
      final offline = PairingService(FakeFamilyBackend(cloud, null), storeA);
      await expectLater(
        offline.createInvite(),
        throwsA(isA<FamilyUnavailable>()),
      );
    });
  });
}
