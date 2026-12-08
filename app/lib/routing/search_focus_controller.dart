import 'package:flutter/widgets.dart';

/// 管理搜索页输入框的聚焦请求，替代全局可变闭包。
///
/// 底栏「搜索」首次进入与重复点按都走这里：两种情况下用户都期待落地后
/// 直接能打字。
class SearchFocusController() extends ChangeNotifier {
  VoidCallback? _focusCallback;

  /// 搜索页还没挂载时收到的聚焦请求。
  ///
  /// 用户从别的页点「搜索」时，点按往往落在搜索分支构建完成之前：那时
  /// 还没有回调可调用，直接丢掉这次点按，用户看到的就是「只进了搜索页，
  /// 键盘没起来」。记下来，等搜索页注册时补发。
  bool _pending = false;

  /// 每次注册递增。补发闭包捕获注册时的值，注册已变化就不再补发——
  /// 方法 tear-off 不保证同一性，不能拿回调本身当身份。
  int _registration = 0;

  /// 已经排到帧末的那次补发对应哪个注册，避免重复排期。
  int? _scheduled;

  /// 由 SearchScreen 在挂载时注册聚焦动作，销毁时传入 null 注销。
  ///
  /// 注册时若已有待处理的请求，补发一次：请求是在搜索页还不可用时发出的。
  /// 注销时丢弃待处理请求——搜索页正在离开，那次点按已经没有意义，留着会在
  /// 下次进入搜索页时莫名弹出搜索视图。
  void register(VoidCallback? callback) {
    _focusCallback = callback;
    final registration = ++_registration;
    if (callback == null) {
      _pending = false;
      return;
    }
    if (_pending) _scheduleDelivery(registration);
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

  /// 注册发生在 SearchScreen 的 initState 里，此刻推搜索视图会撞上「build
  /// 期间不允许改导航栈」的断言，推到帧末再执行。注册通常发生在 build 中、
  /// 帧本来就会到来，但 scheduleFrame 保证这一点不依赖调用时机。
  ///
  /// 请求在送达前一直保持 pending：帧末发现注册已经换人（`didUpdateWidget`
  /// 先注销再注册）时交给最新一次注册重新排期，而不是连同这次点按一起丢掉。
  void _scheduleDelivery(int registration) {
    if (_scheduled == registration) return;
    _scheduled = registration;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scheduled != registration) return;
      _scheduled = null;
      if (registration != _registration) {
        if (_pending && _focusCallback != null) {
          _scheduleDelivery(_registration);
        }
        return;
      }
      _pending = false;
      _focusCallback?.call();
    });
    WidgetsBinding.instance.scheduleFrame();
  }
}
