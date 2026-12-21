import 'package:openkey/src/src.dart';

enum TrashItemKind { entry, collection, card, cryptoWallet, secret }

class TrashItem {
  const TrashItem({
    required this.kind,
    required this.uuid,
    required this.title,
    required this.deletedAt,
    this.subtitle,
    this.entry,
    this.collection,
    this.card,
    this.cryptoWallet,
    this.secret,
  });

  final TrashItemKind kind;
  final String uuid;
  final String title;
  final String? subtitle;
  final DateTime deletedAt;
  final VaultEntry? entry;
  final VaultCollection? collection;
  final WalletCard? card;
  final CryptoWallet? cryptoWallet;
  final DevSecret? secret;

  bool get isCollection => kind == TrashItemKind.collection;
}
