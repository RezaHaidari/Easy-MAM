import 'package:easy_mam/data/cloud/cloud_api_manage.dart';
import 'package:easy_mam/domain/entities/app_settings.dart';
import 'package:easy_mam/features/cloud/cloud_account.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_cloud.dart';
import '../helpers/fakes.dart';

void main() {
  late FakeCloud cloud;
  late ProviderContainer c;

  setUp(() async {
    cloud = await FakeCloud.start();
    final h = TestHarness(settings: AppSettings(cloudServer: cloud.url));
    h.platform.onAuthenticate = (_) async => 'easymam://auth?code=good-code';
    c = ProviderContainer(overrides: h.overrides());
    for (var i = 0; i < 200 && c.read(cloudAccountProvider).phase != CloudPhase.signedOut; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await c.read(cloudAccountProvider.notifier).signIn();
  });
  tearDown(() async {
    c.dispose();
    await cloud.close();
  });

  test('users, groups and their members, and project permissions', () async {
    final api = c.read(cloudApiProvider);
    final users = await api.projectUsers();
    expect(users.map((u) => u.displayName), ['Reza H', 'Sam']);
    expect(users.first.admin, isTrue);

    await api.saveGroup(const UserGroup(id: 0, name: 'Producers'));
    var groups = await api.groups();
    expect(groups.map((g) => g.name), ['Editors', 'Producers']);
    final producers = groups.last;
    await api.saveGroup(UserGroup(id: producers.id, name: 'Producers', active: false));
    expect((await api.groups()).last.active, isFalse);

    await api.addToGroup(producers.id, 1);
    expect(await api.groupMemberships(), [(1, 2), (producers.id, 1)]);
    await api.removeFromGroup(1, 2);
    expect(await api.groupMemberships(), [(producers.id, 1)]);
    await api.deleteGroup(producers.id);
    groups = await api.groups();
    expect(groups.map((g) => g.name), ['Editors']);

    var grants = await api.permissionGrants();
    expect(grants.single.isGroup, isTrue);
    expect(grants.single.allowed, {'canRead', 'canWrite'});
    await api.savePermissionGrant(grants.single.withPermission('canDelete', true).withPermission('canWrite', false));
    await api.savePermissionGrant(const PermissionGrant(userId: 2, allowed: {'canRead'}));
    grants = await api.permissionGrants();
    expect(grants.first.allowed, {'canRead', 'canDelete'});
    expect(grants.last.userId, 2);
    expect(grants.last.isGroup, isFalse);
  });

  test('the metadata schema, formats, transcode presets and the invitation mail server', () async {
    final api = c.read(cloudApiProvider);
    await api.saveMetadataField(0, 'Location', MetaType.text.code);
    final fields = await api.metadataFields();
    expect(fields.map((f) => f.name), ['Reporter', 'Desk', 'Location']);
    final location = fields.last.id;
    await api.saveMetadataField(location, 'Place', MetaType.multilineText.code);
    expect((await api.metadataFields()).last.type, MetaType.multilineText.code);
    await api.addListItem(2, 'Weather');
    expect(cloud.metaItems[2], ['News', 'Sport', 'Weather']);
    await api.removeListItem(2, 'Sport');
    expect(cloud.metaItems[2], ['News', 'Weather']);

    await api.saveMetadataGroup(0, 'Rights');
    var groups = await api.metadataGroups();
    expect(groups.map((g) => g.name), ['Story', 'Rights']);
    expect(groups.map((g) => g.fields), [
      [1],
      <int>[],
    ]);
    await api.addFieldToGroup(groups.last.id, location);
    await api.removeFieldFromGroup(1, 1);
    groups = await api.metadataGroups();
    expect(groups.map((g) => g.fields), [
      <int>[],
      [location],
    ]);
    await api.deleteMetadataGroup(groups.last.id);
    await api.deleteMetadataField(location);
    expect((await api.metadataGroups()).map((g) => g.name), ['Story']);
    expect((await api.metadataFields()).map((f) => f.name), ['Reporter', 'Desk']);

    await api.addSupportedFormat('mxf', 'Video', description: 'MXF OP1a');
    var formats = await api.supportedFormats();
    expect(formats.map((f) => (f.extension, f.type)), [('.mp4', 'Video'), ('.mxf', 'Video')]);
    await api.deleteSupportedFormat(formats.last.id);
    formats = await api.supportedFormats();
    expect(formats, hasLength(1));

    await api.saveTranscodePreset(const TranscodePreset(id: 0, title: 'ProRes 422', xml: '<preset container="mov"/>'));
    var presets = await api.transcodePresets();
    expect(presets.map((p) => p.title), ['H.264 1080p', 'ProRes 422']);
    await api.saveTranscodePreset(TranscodePreset(id: presets.last.id, title: 'ProRes 422 HQ', xml: presets.last.xml));
    presets = await api.transcodePresets();
    expect(presets.last.title, 'ProRes 422 HQ');
    await api.deleteTranscodePreset(presets.last.id);
    expect(await api.transcodePresets(), hasLength(1));

    final stored = await api.setInvitationMailSettings(
      host: 'smtp.example.com',
      port: 587,
      email: 'news@example.com',
      password: 'secret',
    );
    expect(stored, isTrue);
    expect(cloud.mailSettings, {
      'host': 'smtp.example.com',
      'port': 587,
      'email': 'news@example.com',
      'password': 'secret',
    });
  });
}
