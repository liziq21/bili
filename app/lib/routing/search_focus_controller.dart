import 'package:flutter/widgets.dart';

/// 管理搜索页输入框的聚焦请求，替代全局可变闭包。
///
/// 底栏「搜索」首次进入与重复点按都走这里：两种情况下用户都期待落地后
/// 直接能打字。
class SearchFocusController() extends ChangeNotifier {
  /// 活跃注册，按注册顺序排列；最近注册的排在最后。
  ///
  /// 每个注册持有独立身份，注销按身份移除，不依赖 dispose 的先后顺序：
  /// 源切换让带 key 的搜索分支重建时，新输入框先注册、旧输入框随后销毁，
  /// 乱序注销也只会移除自己的注册，不会误删别的页面的回调。
  final List<_FocusRegistration> _registrations = [];

  VoidCallback? get _focusCallback =>
      _registrations.isEmpty ? null : _registrations.last.callback;

  /// 搜索页还没挂载时收到的聚焦请求。
  ///
  /// 用户从别的页点「搜索」时，点按往往落在搜索分支构建完成之前：那时
  /// 还没有回调可调用，直接丢掉这次点按，用户看到的就是「只进了搜索页，
  /// 键盘没起来」。记下来，等搜索页注册时补发。
  bool _pending = false;

  /// 注册集合每变化一次就递增。补发闭包捕获排期时的值，集合已变化就不再
  /// 补发——方法 tear-off 不保证同一性，不能拿回调本身当身份。
  int _revision = 0;

  /// 已经排到帧末的那次补发对应哪个修订，避免重复排期。
  int? _scheduled;

  /// 每次进入搜索目的地的请求递增：后一次进入请求会让前一次失效；离开搜索页
  /// 由 [requestEntryFocus] 的 `isSearchEntryActive` 判定。迟到的设置读取结果
  /// 因此不会唤起键盘。
  int _entryRequestId = 0;

  /// 进入请求的活跃性检查，在聚焦真正执行前再验证一次。
  ///
  /// 设置读取完成到帧末送达之间还隔着一帧：这期间用户可能已经切走，排期的
  /// 聚焦必须跟着作废。
  bool Function()? _entryActiveCheck;

  /// 由 SearchScreen 在挂载时登记聚焦动作，返回注销句柄。
  ///
  /// 句柄按注册身份注销，与注册/销毁的先后顺序无关：乱序销毁只会移除自己的
  /// 注册，不会误删其他页面留下的回调。返回的函数可重复调用，重复注销是
  /// 无害的空操作。
  ///
  /// 注册时若已有待处理的请求，补发一次：请求是在搜索页还不可用时发出的。
  /// 最后一个注册注销时丢弃待处理请求——搜索页正在离开，那次点按已经没有
  /// 意义，留着会在下次进入搜索页时莫名弹出搜索视图。
  VoidCallback register(VoidCallback callback) {
    final entry = _FocusRegistration(callback);
    _registrations.add(entry);
    _afterRegistrationsChanged();
    return () => _unregister(entry);
  }

  void _unregister(_FocusRegistration entry) {
    if (_registrations.remove(entry)) _afterRegistrationsChanged();
  }

  void _afterRegistrationsChanged() {
    final revision = ++_revision;
    if (_registrations.isEmpty) {
      _pending = false;
      _entryActiveCheck = null;
      return;
    }
    if (_pending) _scheduleDelivery(revision);
  }

  /// 底栏点按搜索 Tab（首次进入或重复点按）时触发聚焦。
  ///
  /// 搜索页尚未挂载时记下请求，等它注册时再补发。
  void requestFocus() {
    final callback = _focusCallback;
    if (callback == null) {
      _pending = true;
      return;
    }
    callback();
  }

  /// 进入搜索目的地时按应用级设置决定是否聚焦。
  ///
  /// [readAutoExpandKeyboard] 在调用时同步发起，读取「进入搜索页自动展开键盘」
  /// 的持久化值；[isSearchEntryActive] 在读取完成后确认这次进入是否仍然有效。
  /// 两者分开是因为读取是异步的：期间用户可能已经切到别的目的地，或被推入的
  /// 详情页盖住搜索页，那时迟到的结果既不能聚焦，也不能留下待补发的请求。
  Future<void> requestEntryFocus({
    required Future<bool> Function() readAutoExpandKeyboard,
    required bool Function() isSearchEntryActive,
  }) async {
    final requestId = ++_entryRequestId;
    bool enabled;
    try {
      enabled = await readAutoExpandKeyboard();
    } on Object {
      // 读不到设置时按默认关闭处理：宁可少弹一次键盘，也不在用户没要求时弹。
      return;
    }
    if (requestId != _entryRequestId) return;
    if (!enabled || !isSearchEntryActive()) return;
    _scheduleEntryFocus(isSearchEntryActive);
  }

  /// 把进入时的聚焦推到帧末，并在送达前再确认一次入口仍然活跃。
  ///
  /// 进入事件由 `goBranch` 之后触发，但分支切换要到下一帧才提交：此刻搜索页
  /// 要么还没构建（没有注册），要么还不是当前分支。立即聚焦会作用在一个不可
  /// 见的页面上，对搜索视图而言还会撞上「build 期间不允许改导航栈」的断言。
  /// 推到帧末后分支切换已经提交；从读取完成到帧末之间的切走由 [entryActiveCheck]
  /// 兜住。没有注册时保持 pending，由 [register] 在挂载时补发。
  void _scheduleEntryFocus(bool Function() isSearchEntryActive) {
    _pending = true;
    _entryActiveCheck = isSearchEntryActive;
    if (_focusCallback == null) return;
    _scheduleDelivery(++_revision);
  }

  /// 注册发生在 SearchScreen 的 initState 里，此刻推搜索视图会撞上「build
  /// 期间不允许改导航栈」的断言，推到帧末再执行。注册通常发生在 build 中、
  /// 帧本来就会到来，但 scheduleFrame 保证这一点不依赖调用时机。
  ///
  /// 请求在送达前一直保持 pending：帧末发现注册集合已变化（如源切换时新
  /// 输入框先注册、旧的随后注销）时交给最新一次注册重新排期，而不是连同这次
  /// 点按一起丢掉。若这次变化让注册集合清空，pending 按 [register] 的规则丢弃
  /// ——例如唯一注册在 `didUpdateWidget` 里先注销、同一帧再注册时，这次点按
  /// 不会补发。
  void _scheduleDelivery(int revision) {
    if (_scheduled == revision) return;
    _scheduled = revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scheduled != revision) return;
      _scheduled = null;
      if (revision != _revision) {
        if (_pending && _focusCallback != null) {
          _scheduleDelivery(_revision);
        }
        return;
      }
      _pending = false;
      final activeCheck = _entryActiveCheck;
      _entryActiveCheck = null;
      if (activeCheck != null && !activeCheck()) return;
      _focusCallback?.call();
    });
    WidgetsBinding.instance.scheduleFrame();
  }
}

/// 一次聚焦回调注册。
///
/// 只承载回调本身，身份由对象相等性（默认按引用）决定：注销时从列表里移除
/// 这一个对象，不会影响其他注册。
final class _FocusRegistration(final VoidCallback callback);
