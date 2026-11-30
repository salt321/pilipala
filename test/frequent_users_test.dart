import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/models/dynamics/up.dart';
import 'package:pilipala/models/follow/result.dart';

void main() {
  test('保持服务端顺序并合并更新标记，不保留未入榜用户', () {
    final data = FollowUpModel(upList: [
      UpItem(mid: 1, hasUpdate: true),
      UpItem(mid: 2, hasUpdate: false),
      UpItem(mid: 3, hasUpdate: true),
    ]);
    data.applyFrequentUsers([
      FollowItemModel(mid: 2, uname: '第二位用户', face: 'face2'),
      FollowItemModel(mid: 1, uname: '第一位用户', face: 'face1'),
      FollowItemModel(mid: 4, uname: '新增用户'),
    ]);
    expect(data.upList!.map((item) => item.mid), [2, 1, 4]);
    expect(data.upList!.map((item) => item.hasUpdate), [false, true, false]);
    expect(data.upList!.first.face, 'face2');
    expect(data.frequentLoaded, true);
    expect(data.frequentFailed, false);
  });

  test('去除无效UID和重复项，不改变原输入列表', () {
    final users = [
      FollowItemModel(mid: 0),
      FollowItemModel(),
      FollowItemModel(mid: 2),
      FollowItemModel(mid: 2),
      FollowItemModel(mid: -1)
    ];
    final data = FollowUpModel()..applyFrequentUsers(users);
    expect(data.upList!.map((item) => item.mid), [2]);
    expect(users.length, 5);
  });

  test('成功空列表不伪造排名并清除失败标记', () {
    final data = FollowUpModel(upList: [UpItem(mid: 1)])..frequentFailed = true;
    data.applyFrequentUsers([]);
    expect(data.upList, isEmpty);
    expect(data.frequentLoaded, true);
    expect(data.frequentFailed, false);
  });
}
