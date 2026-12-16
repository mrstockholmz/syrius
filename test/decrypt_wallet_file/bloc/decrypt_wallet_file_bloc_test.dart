import 'dart:async';
import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hex/hex.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as path;
import 'package:zenon_syrius_wallet_flutter/platform/platform.dart';
import 'package:zenon_syrius_wallet_flutter/rearchitecture/features/features.dart';
import 'package:zenon_syrius_wallet_flutter/utils/wallet_file.dart';
import 'package:znn_sdk_dart/znn_sdk_dart.dart';

class _MockKeyStoreWalletFile extends Mock implements KeyStoreWalletFile {}

void main() {
  group('DecryptWalletFileBloc', () {
    late _MockKeyStoreWalletFile walletFile;

    setUp(() {
      walletFile = _MockKeyStoreWalletFile();
    });

    test('initial state is DecryptWalletFileInitial', () {
      final DecryptWalletFileBloc bloc = DecryptWalletFileBloc(
        decryptWalletFile: (_, _) async => walletFile,
      );
      addTearDown(bloc.close);

      expect(bloc.state, const DecryptWalletFileInitial());
    });

    blocTest<DecryptWalletFileBloc, DecryptWalletFileState>(
      'emits [loading, success] when decryption succeeds',
      build: () => DecryptWalletFileBloc(
        decryptWalletFile: (String path, String password) async {
          expect(path, '/tmp/wallet');
          expect(password, 'Secret123!');
          return walletFile;
        },
      ),
      act: (DecryptWalletFileBloc bloc) => bloc.add(
        const DecryptWalletFileRequested(
          path: '/tmp/wallet',
          password: 'Secret123!',
        ),
      ),
      expect: () => <DecryptWalletFileState>[
        const DecryptWalletFileLoading(),
        DecryptWalletFileSuccess(walletFile: walletFile),
      ],
    );

    blocTest<DecryptWalletFileBloc, DecryptWalletFileState>(
      'emits [loading, failure(isIncorrectPassword: true)] on wrong password',
      build: () => DecryptWalletFileBloc(
        decryptWalletFile: (_, _) =>
            Future<WalletFile>.error(IncorrectPasswordException()),
      ),
      act: (DecryptWalletFileBloc bloc) => bloc.add(
        const DecryptWalletFileRequested(
          path: '/tmp/wallet',
          password: 'wrong',
        ),
      ),
      expect: () => <Matcher>[
        isA<DecryptWalletFileLoading>(),
        isA<DecryptWalletFileFailure>()
            .having(
              (DecryptWalletFileFailure s) => s.isIncorrectPassword,
              'isIncorrectPassword',
              isTrue,
            )
            .having(
              (DecryptWalletFileFailure s) => s.error,
              'error',
              isA<IncorrectPasswordException>(),
            ),
      ],
    );

    blocTest<DecryptWalletFileBloc, DecryptWalletFileState>(
      'emits [loading, failure(reason: fileTooLarge)] on '
      'WalletFileReadException',
      build: () => DecryptWalletFileBloc(
        decryptWalletFile: (_, _) => Future<WalletFile>.error(
          WalletFileReadException(
            WalletFileReadFailureReason.fileTooLarge,
            'Wallet file is too large',
          ),
        ),
      ),
      act: (DecryptWalletFileBloc bloc) => bloc.add(
        const DecryptWalletFileRequested(
          path: '/tmp/huge.bak',
          password: 'Secret123!',
        ),
      ),
      expect: () => <Matcher>[
        isA<DecryptWalletFileLoading>(),
        isA<DecryptWalletFileFailure>()
            .having(
              (DecryptWalletFileFailure s) => s.isIncorrectPassword,
              'isIncorrectPassword',
              isFalse,
            )
            .having(
              (DecryptWalletFileFailure s) => s.reason,
              'reason',
              DecryptWalletFileFailureReason.fileTooLarge,
            )
            .having(
              (DecryptWalletFileFailure s) => s.error,
              'error',
              isA<WalletFileReadException>(),
            ),
      ],
    );

    blocTest<DecryptWalletFileBloc, DecryptWalletFileState>(
      'classifies notFound, notRegularFile, unsupportedWalletType, and '
      'FormatException',
      build: () {
        int call = 0;
        return DecryptWalletFileBloc(
          decryptWalletFile: (_, _) {
            call += 1;
            return switch (call) {
              1 => Future<WalletFile>.error(
                WalletFileReadException(
                  WalletFileReadFailureReason.notFound,
                  'missing',
                ),
              ),
              2 => Future<WalletFile>.error(
                WalletFileReadException(
                  WalletFileReadFailureReason.notRegularFile,
                  'dir',
                ),
              ),
              3 => Future<WalletFile>.error(
                WalletFileReadException(
                  WalletFileReadFailureReason.unsupportedWalletType,
                  'unsupported',
                ),
              ),
              _ => Future<WalletFile>.error(
                const FormatException('Invalid keystore file format'),
              ),
            };
          },
        );
      },
      act: (DecryptWalletFileBloc bloc) async {
        bloc.add(const DecryptWalletFileRequested(path: '/1', password: 'p'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(const DecryptWalletFileRequested(path: '/2', password: 'p'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(const DecryptWalletFileRequested(path: '/3', password: 'p'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(const DecryptWalletFileRequested(path: '/4', password: 'p'));
      },
      expect: () => <Matcher>[
        isA<DecryptWalletFileLoading>(),
        isA<DecryptWalletFileFailure>().having(
          (DecryptWalletFileFailure s) => s.reason,
          'reason',
          DecryptWalletFileFailureReason.fileNotFound,
        ),
        isA<DecryptWalletFileLoading>(),
        isA<DecryptWalletFileFailure>().having(
          (DecryptWalletFileFailure s) => s.reason,
          'reason',
          DecryptWalletFileFailureReason.notRegularFile,
        ),
        isA<DecryptWalletFileLoading>(),
        isA<DecryptWalletFileFailure>().having(
          (DecryptWalletFileFailure s) => s.reason,
          'reason',
          DecryptWalletFileFailureReason.unsupportedWalletType,
        ),
        isA<DecryptWalletFileLoading>(),
        isA<DecryptWalletFileFailure>().having(
          (DecryptWalletFileFailure s) => s.reason,
          'reason',
          DecryptWalletFileFailureReason.invalidKeystoreFormat,
        ),
      ],
    );

    test('drops concurrent decrypt requests while in flight', () async {
      int calls = 0;
      final Completer<WalletFile> completer = Completer<WalletFile>();
      final DecryptWalletFileBloc bloc = DecryptWalletFileBloc(
        decryptWalletFile: (_, _) {
          calls += 1;
          return completer.future;
        },
      );
      addTearDown(bloc.close);

      bloc
        ..add(const DecryptWalletFileRequested(path: '/a', password: 'p1'))
        ..add(const DecryptWalletFileRequested(path: '/b', password: 'p2'));

      await Future<void>.delayed(Duration.zero);
      completer.complete(walletFile);
      await expectLater(
        bloc.stream,
        emitsThrough(DecryptWalletFileSuccess(walletFile: walletFile)),
      );

      expect(calls, 1);
    });

    test('closes decrypted wallet file if bloc closes while decryption is in '
        'flight', () async {
      when(walletFile.close).thenAnswer((_) async {});
      final Completer<WalletFile> completer = Completer<WalletFile>();
      final DecryptWalletFileBloc bloc =
          DecryptWalletFileBloc(decryptWalletFile: (_, _) => completer.future)
            ..add(
              const DecryptWalletFileRequested(
                path: '/tmp/wallet',
                password: 'pw',
              ),
            );
      await Future<void>.delayed(Duration.zero);

      await bloc.close();
      completer.complete(walletFile);
      await Future<void>.delayed(Duration.zero);

      verify(walletFile.close).called(1);
    });

    for (final (String label, PlatformCapabilities caps)
        in <(String, PlatformCapabilities)>[
          ('desktop (parallel KDF)', const RuntimePlatformCapabilities.linux()),
          (
            'mobile (sequential KDF)',
            const RuntimePlatformCapabilities.android(),
          ),
        ]) {
      test('imports a keystore whose wrapped HTLC key uses an older password '
          '($label) while default decrypt stays fail-closed', () async {
        final Directory dir = await Directory.systemTemp.createTemp(
          'syrius-import-stale-htlc-',
        );
        addTearDown(() => dir.delete(recursive: true));
        final String walletPath = path.join(dir.path, 'wallet.json');
        final KeyStore keyStore = await KeyStore.newRandom();
        final String mnemonic = keyStore.mnemonic!;
        final String baseAddress =
            (await (await keyStore.getAccount()).getAddress()).toString();
        final List<int> originalHtlcKey = WalletFile.generateRandomHtlcDbKey();
        await WalletFile.write(
          walletPath,
          'pw0',
          HEX.decode(keyStore.entropy),
          metadata: <String, dynamic>{
            baseAddressKey: baseAddress,
            walletTypeKey: keyStoreWalletType,
            htlcDbKeyMetadataKey: await WalletFile.wrapHtlcDbKey(
              originalHtlcKey,
              'pw0',
            ),
          },
        );
        // Older builds changed the outer password without re-wrapping
        // metadata['htlcDbKey'].
        final EncryptedFile before = await WalletFile.read(walletPath);
        final List<int> payload = await before.decrypt('pw0');
        await WalletFile.write(
          walletPath,
          'pw1',
          payload,
          metadata: before.metadata,
        );

        // Unlock must still require explicit HTLC key recovery.
        await expectLater(
          WalletFile.decrypt(walletPath, 'pw1', capabilities: caps),
          throwsA(isA<HtlcDbKeyRekeyRequiredException>()),
        );

        // Import only needs the verified mnemonic and creates a fresh
        // keystore (with a fresh HTLC key) under a new password.
        final DecryptWalletFileBloc bloc = DecryptWalletFileBloc(
          capabilities: caps,
        );
        addTearDown(bloc.close);
        final Future<List<DecryptWalletFileState>> states = bloc.stream
            .take(2)
            .toList();
        bloc.add(DecryptWalletFileRequested(path: walletPath, password: 'pw1'));
        final List<DecryptWalletFileState> emitted = await states;
        expect(emitted.first, const DecryptWalletFileLoading());
        expect(emitted.last, isA<DecryptWalletFileSuccess>());
        final WalletFile imported =
            (emitted.last as DecryptWalletFileSuccess).walletFile;
        final String? extracted = await imported.access<String?>(
          (Wallet wallet) =>
              Future<String?>.value((wallet as KeyStore).mnemonic),
        );
        expect(extracted, mnemonic);
        await imported.close();

        // A wrong outer password is still rejected as an incorrect password.
        final DecryptWalletFileBloc wrongBloc = DecryptWalletFileBloc(
          capabilities: caps,
        );
        addTearDown(wrongBloc.close);
        final Future<List<DecryptWalletFileState>> wrongStates = wrongBloc
            .stream
            .take(2)
            .toList();
        wrongBloc.add(
          DecryptWalletFileRequested(path: walletPath, password: 'bad'),
        );
        final List<DecryptWalletFileState> wrongEmitted = await wrongStates;
        expect(
          wrongEmitted.last,
          isA<DecryptWalletFileFailure>()
              .having(
                (DecryptWalletFileFailure s) => s.isIncorrectPassword,
                'isIncorrectPassword',
                isTrue,
              )
              .having(
                (DecryptWalletFileFailure s) => s.error,
                'error',
                isA<IncorrectPasswordException>(),
              ),
        );
      });
    }
  });
}
