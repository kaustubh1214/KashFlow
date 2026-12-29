import 'package:flutter/widgets.dart';

/// The Phosphor icons the app uses. One line weight, one colour.
abstract final class KashIcons {
  static const _family = 'Phosphor';

  static const house = IconData(0xe2c2, fontFamily: _family);
  static const list = IconData(0xebe0, fontFamily: _family);
  static const chart = IconData(0xeaa6, fontFamily: _family);
  static const search = IconData(0xe30c, fontFamily: _family);
  static const plus = IconData(0xe3d4, fontFamily: _family);
  static const gear = IconData(0xe270, fontFamily: _family);
  static const check = IconData(0xe182, fontFamily: _family);
  static const close = IconData(0xe4f6, fontFamily: _family);
  static const back = IconData(0xe138, fontFamily: _family);
  static const forward = IconData(0xe13a, fontFamily: _family);
  static const transfer = IconData(0xe0a0, fontFamily: _family);
  static const message = IconData(0xe17a, fontFamily: _family);
  static const bell = IconData(0xe0ce, fontFamily: _family);
  static const download = IconData(0xe20c, fontFamily: _family);
  static const cloud = IconData(0xe1b0, fontFamily: _family);
  static const cloudOff = IconData(0xe1b6, fontFamily: _family);
  static const shield = IconData(0xe40c, fontFamily: _family);
  static const key = IconData(0xe2d6, fontFamily: _family);
  static const copy = IconData(0xe1ca, fontFamily: _family);
  static const eye = IconData(0xe220, fontFamily: _family);
  static const eyeOff = IconData(0xe224, fontFamily: _family);
  static const target = IconData(0xe47c, fontFamily: _family);
  static const trash = IconData(0xe4a6, fontFamily: _family);
  static const signOut = IconData(0xe42a, fontFamily: _family);
  static const chat = IconData(0xe16e, fontFamily: _family);
  static const send = IconData(0xe08e, fontFamily: _family);
  static const sort = IconData(0xeadc, fontFamily: _family);
  static const never = IconData(0xe3de, fontFamily: _family);
  static const document = IconData(0xe23a, fontFamily: _family);

  static IconData category(String name) => switch (name) {
    'Food' => _forkKnife,
    'Groceries' => _basket,
    'Travel' => _train,
    'Shopping' => _tote,
    'Bills' => _receipt,
    'Rent' => _home,
    'Health' => _heartbeat,
    'Entertainment' => _film,
    'Education' => _graduation,
    _ => _wallet,
  };

  static const _forkKnife = IconData(0xe262, fontFamily: _family);
  static const _basket = IconData(0xe964, fontFamily: _family);
  static const _train = IconData(0xe496, fontFamily: _family);
  static const _tote = IconData(0xe494, fontFamily: _family);
  static const _receipt = IconData(0xe3ec, fontFamily: _family);
  static const _home = IconData(0xe2c4, fontFamily: _family);
  static const _heartbeat = IconData(0xe2ac, fontFamily: _family);
  static const _film = IconData(0xe792, fontFamily: _family);
  static const _graduation = IconData(0xe62c, fontFamily: _family);
  static const _wallet = IconData(0xe68a, fontFamily: _family);
}
