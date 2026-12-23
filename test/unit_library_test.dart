import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/library_tree.dart';
import 'package:shoucangjia/disk_name.dart';
import 'package:shoucangjia/unit_library.dart';

BasicLib basic(String id, String rel, {int authors = 1, int works = 10}) =>
    BasicLib(
      id: id,
      name: rel.split('/').last,
      rel: rel,
      bigId: '',
      authors: authors,
      works: works,
    );

void main() {
  group('splitRel / relFromPath', () {
    test('统一分隔符并去掉空段', () {
      expect(splitRel('a//b/c/'), ['a', 'b', 'c']);
      expect(splitRel('a\\b'), ['a', 'b']);
      expect(splitRel(''), isEmpty);
    });

    test('去掉库根前缀', () {
      expect(
        relFromPath('/vol1/x/Secret/(1) A/(2) B', '/vol1/x/Secret'),
        '(1) A/(2) B',
      );
      expect(relFromPath('/other/(1) A', '/vol1/x/Secret'), 'other/(1) A');
    });
  });

  group('buildUnitTree 层级与收敛', () {
    test('取消和恢复上级节点时保留深层节点和基础库归属', () {
      for (final marks in [
        ['a', 'a/b/c'], ['a/b/c'], ['a', 'a/b/c'],
      ]) {
        final tree = buildUnitTree(
          nodes: nodesFromMarks(marks),
          basics: [basic('1', 'a/b/c/d')],
        )!;
        expect(tree.children.single.id, marks.first);
        expect(unitOfBasics(tree), {'1': 'a/b/c'});
        expect(unitForBasic(tree, '1')!.basics, hasLength(1));
      }
    });

    test('顶级单元库成单元库，基础库挂在最深节点下', () {
      final nodes = [
        const LibNode(id: 'big-01', rel: '(1) A', name: '(1) A'),
        const LibNode(id: 'grp-01', rel: '(1) A/(9) 子节点', name: '(9) 子节点'),
      ];
      final tree = buildUnitTree(
        nodes: nodes,
        basics: [
          basic('l1', '(1) A/(2) 直属'),
          basic('l2', '(1) A/(9) 子节点/(3) 深层'),
        ],
      )!;

      expect(tree.name, 'SECRET');
      expect(tree.children.length, 1);
      final a = tree.children.first;
      expect(a.name, '(1) A');
      expect(a.basics.map((b) => b.id), ['l1']);
      expect(a.children.length, 1);
      expect(a.children.first.basics.map((b) => b.id), ['l2']);
      // 父节点不重复认领子节点的基础库
      expect(a.works, 20);
      expect(a.basicCount, 2);
    });

    test('同一路径多节点只保留一个（取最下级不重复认领）', () {
      final nodes = [
        const LibNode(id: 'n1', rel: '(1) A', name: '(1) A'),
        const LibNode(id: 'n2', rel: '(1) A', name: '(1) A 重复'),
      ];
      final tree = buildUnitTree(nodes: nodes, basics: [basic('l1', '(1) A/x')])!;
      expect(tree.children.length, 1);
      expect(tree.children.first.basics.length, 1);
    });

    test('空单元库整棵子树消失', () {
      final nodes = [
        const LibNode(id: 'empty', rel: '(9) 空', name: '(9) 空'),
        const LibNode(id: 'kept', rel: '(1) A', name: '(1) A'),
      ];
      final tree = buildUnitTree(nodes: nodes, basics: [basic('l1', '(1) A/x')])!;
      expect(tree.children.map((c) => c.name), ['(1) A']);
    });

    test('无节点归属的基础库归入默认顶级单元库', () {
      final tree = buildUnitTree(
        nodes: const [LibNode(id: 'big-01', rel: '(1) A', name: '(1) A')],
        basics: [basic('l1', '(1) A/x'), basic('l2', '(5) 无节点/x')],
        topName: 'SECRET',
      )!;
      final secret = tree.children.firstWhere((c) => c.name == 'SECRET');
      expect(secret.basics.map((b) => b.id), ['l2']);
      expect(tree.children.length, 2);
    });

    test('没有任何基础库时整棵树消失', () {
      expect(buildUnitTree(nodes: const [], basics: const []), isNull);
    });

    test('多级嵌套按名称排序，深度优先取全部基础库', () {
      final tree = buildUnitTree(
        nodes: const [
          LibNode(id: 'b2', rel: '(2) B', name: '(2) B'),
          LibNode(id: 'b1', rel: '(1) A', name: '(1) A'),
        ],
        basics: [basic('l1', '(2) B/x'), basic('l2', '(1) A/y')],
      )!;
      expect(tree.children.map((c) => c.name), ['(1) A', '(2) B']);
      expect(tree.allBasics.map((b) => b.id), ['l2', 'l1']);
    });
  });

  group('nodesFromV2', () {
    test('合并大库与分组节点，缺 rel 时按 root 推导', () {
      final json = {
        'bigLibraries': [
          {'id': 'big-01', 'name': '(1) A', 'path': '/r/Secret/(1) A'},
        ],
        'groups': [
          {
            'id': 'grp-01',
            'name': '(9) G',
            'path': '/r/Secret/(1) A/(9) G',
            'basic_ids': ['l1'],
          },
        ],
      };
      final nodes = nodesFromV2(json, root: '/r/Secret');
      expect(nodes.map((n) => n.rel), ['(1) A', '(1) A/(9) G']);
      expect(nodes.last.name, '(9) G');
    });

    test('手动模式：空节点＝只有顶级 SECRET，不回退自动节点', () {
      final json = {
        'nodesMode': 'manual',
        'nodes': <dynamic>[],
        'bigLibraries': [
          {'id': 'big-01', 'name': '(1) A', 'path': '/r/Secret/(1) A'},
        ],
        'groups': [
          {'id': 'grp-01', 'name': '(9) G', 'path': '/r/Secret/(1) A/(9) G'},
        ],
      };
      expect(nodesFromV2(json, root: '/r/Secret'), isEmpty);
    });

    test('手动模式：不读 libraries.json 的 nodes（旧自动节点残留）', () {
      // owner 2026-11-28：「有些没被设为单元库的文件夹被当成单元库」。
      //
      // `/api/libraries.json` 里 `nodes` 是旧自动扫描残留（实测 48 条），
      // 而 `/api/nodes`（owner 真正勾过的那份）只有 31 条。手动模式下若读
      // `json['nodes']`，那 17 条从未勾选的三级目录会变成单元库卡片。
      //
      // 手动模式的节点唯一来源是调用方从 `/api/nodes` 拿到的 `markRels`
      // （走 `nodesFromMarks`）。 `nodesFromV2` 在 manual 下必须返回空。
      final json = {
        'nodesMode': 'manual',
        'nodes': [
          {'id': 'nd-001', 'rel': '(1) A', 'name': '(1) A'},
          {'id': 'nd-002', 'rel': '(1) A/(1) a', 'name': '(1) a'},
        ],
        'bigLibraries': <dynamic>[],
        'groups': <dynamic>[],
      };
      final nodes = nodesFromV2(json);
      expect(nodes, isEmpty,
          reason: '手动模式只认 /api/nodes，不得把旧自动节点当单元库');
    });
  });

  test('formatCount 千/万分位', () {
    expect(formatCount(999), '999');
    expect(formatCount(1200), '1.2k');
    expect(formatCount(12345), '1.2万');
  });
  group('基础库名称以磁盘目录为准', () {
    test('rel 末段优先，name 仅空 rel 兜底', () {
      expect(diskNameOf('(1) A', '(2) B'), '(1) A');
      expect(diskNameOf('(1) A', '(1) A'), '(1) A');
      expect(diskNameOf('', '旧名'), '旧名');
      expect(diskNameOf('/x/(3) C', ''), '(3) C');
    });

    test('nodesFromV2：name 与 rel 不一致时取 rel 末段', () {
      final nodes = nodesFromV2({
        'nodesMode': 'auto',
        'bigLibraries': [
          {'id': 'b1', 'rel': '(1) A', 'name': '旧名'},
        ],
        'groups': <dynamic>[],
      }, root: '/r');
      expect(nodes.first.name, '(1) A');
    });
  });
}
