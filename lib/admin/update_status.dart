import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';

import '../models/report.dart';
import '../services/admin_service.dart';
import '../services/admin_local_store.dart';
import '../widgets/admin_widgets.dart';

class UpdateStatus extends StatefulWidget {
  final AdminService service;
  final Report report;
  final List<Report> linked;
  const UpdateStatus({
    super.key,
    required this.service,
    required this.report,
    this.linked = const [],
  });
  @override
  State<UpdateStatus> createState() => _UpdateStatusState();
}

class _UpdateStatusState extends State<UpdateStatus> {
  final form = GlobalKey<FormState>();
  final remarks = TextEditingController();
  bool resolve = false,
      saving = false,
      dirty = false,
      allowExit = false,
      picking = false;
  bool scopeChecked = false, outcomeChecked = false, locating = false;
  bool draftBusy = false;
  String? proximityNote;
  XFile? image;
  Uint8List? preview;
  Report get r => widget.report;
  bool get groupUpdate => widget.linked.isNotEmpty;
  @override
  void dispose() {
    remarks.dispose();
    super.dispose();
  }

  Future<void> pick(ImageSource source) async {
    if (picking || saving) return;
    setState(() => picking = true);
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final ext = picked.name.split('.').last.toLowerCase();
      if (bytes.isEmpty ||
          bytes.length > 5 * 1024 * 1024 ||
          !['jpg', 'jpeg', 'png', 'webp'].contains(ext))
        throw StateError('Select a JPEG, PNG or WebP image up to 5 MiB.');
      if (mounted)
        setState(() {
          image = picked;
          preview = bytes;
          dirty = true;
        });
    } catch (e) {
      if (mounted) feedback(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> checkProximity() async {
    if (locating || saving) return;
    setState(() => locating = true);
    try {
      final client = widget.service.client;
      final account = client.auth.currentUser?.id;
      if (account == null) return;
      final row = await client
          .from('reports')
          .select('latitude,longitude')
          .eq('id', r.id)
          .single()
          .timeout(AdminService.timeout);
      final latitude = (row['latitude'] as num?)?.toDouble();
      final longitude = (row['longitude'] as num?)?.toDouble();
      if (latitude == null || longitude == null) {
        if (mounted) feedback(context, 'No report GPS coordinate recorded.');
        return;
      }
      if (!mounted || !resolve || client.auth.currentUser?.id != account) {
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) feedback(context, 'Enable device location to compare.');
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        if (mounted) feedback(context, 'Location permission not granted.');
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      final distance = Geolocator.distanceBetween(
        position.latitude,
        position.longitude,
        latitude,
        longitude,
      );
      if (!mounted || !resolve || client.auth.currentUser?.id != account) {
        return;
      }
      if (!distance.isFinite || !position.accuracy.isFinite) {
        feedback(context, 'GPS measurement unavailable.');
        return;
      }
      setState(() {
        proximityNote =
            'Device approximately ${distance.round()} m from report GPS '
            '(accuracy ±${position.accuracy.round()} m); '
            'proximity is not proof of repair.';
        dirty = true;
      });
    } catch (_) {
      if (mounted) feedback(context, 'Unable to compare GPS locations.');
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  String get submittedRemarks {
    final text = remarks.text.trim();
    if (!resolve) return text;
    return [
      text,
      groupUpdate
          ? 'Admin checks: all linked issues reviewed; completion confirmed for every active member.'
          : 'Admin checks: scope reviewed; completion confirmed.',
      if (proximityNote != null) proximityNote!,
    ].join('\n');
  }

  Future<void> localDraft(bool restore) async {
    final account = widget.service.currentAccountId;
    if (account == null || draftBusy || saving || picking || locating) return;
    setState(() => draftBusy = true);
    try {
      if (restore) {
        final value = await AdminLocalStore.instance.statusDraft(account, r);
        if (!mounted || widget.service.currentAccountId != account) return;
        if (value == null) {
          feedback(context, 'No matching draft. Older versions expire.');
          return;
        }
        setState(() {
          resolve = value;
          scopeChecked = false;
          outcomeChecked = false;
          proximityNote = null;
          image = null;
          preview = null;
          dirty = true;
        });
        feedback(
          context,
          'Status selection restored. Verify the work and enter remarks again.',
        );
      } else {
        await AdminLocalStore.instance.saveStatusDraft(account, r, resolve);
        if (widget.service.currentAccountId != account) {
          await AdminLocalStore.instance.clear(account);
          return;
        }
        if (mounted) feedback(context, 'Status selection saved locally.');
      }
    } catch (_) {
      if (mounted) feedback(context, 'Unable to access the local draft.');
    } finally {
      if (mounted) setState(() => draftBusy = false);
    }
  }

  Future<void> leave() async {
    if (saving || picking || locating || draftBusy) return;
    if (!dirty ||
        await confirmAction(
          context,
          'Discard changes?',
          'Unsaved status changes will be lost.',
        )) {
      if (mounted) {
        setState(() => allowExit = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.pop(context);
        });
      }
    }
  }

  Future<void> save() async {
    if (saving ||
        picking ||
        locating ||
        draftBusy ||
        !form.currentState!.validate()) {
      return;
    }
    if (resolve && (!scopeChecked || !outcomeChecked)) {
      feedback(context, 'Complete both verification checks before resolving.');
      return;
    }
    if (submittedRemarks.length > 1000) {
      feedback(context, 'Shorten the remarks to fit the completion record.');
      return;
    }
    final msg =
        (groupUpdate
            ? 'Linked reports: ${widget.linked.map((item) => item.reference).join(', ')}'
            : r.reference) +
        '\nCurrent: ' +
        r.status +
        '\nNew: ' +
        (resolve ? 'Resolved' : 'In Progress') +
        '\nRemarks: ' +
        submittedRemarks +
        '\nEvidence: ' +
        (image?.name ?? 'None') +
        (resolve ? '\nResolved reports become read-only.' : '');
    if (!await confirmAction(
      context,
      groupUpdate
          ? (resolve ? 'Resolve all linked reports?' : 'Record group progress?')
          : (resolve ? 'Resolve report?' : 'Record progress?'),
      msg,
    ))
      return;
    if (!mounted) return;
    setState(() => saving = true);
    final account = widget.service.currentAccountId;
    try {
      await widget.service.update(
        r,
        resolve,
        submittedRemarks,
        resolve ? image : null,
        linked: widget.linked,
      );
      if (account != null) {
        try {
          for (final item in groupUpdate ? widget.linked : [r]) {
            await AdminLocalStore.instance.removeStatusDraft(account, item.id);
          }
        } catch (_) {}
      }
      if (!mounted) return;
      feedback(context, groupUpdate
          ? '${widget.linked.length} linked reports updated.'
          : (resolve ? 'Report resolved.' : 'Progress recorded.'));
      setState(() => allowExit = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context, true);
      });
    } catch (e) {
      if (mounted) feedback(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop:
        allowExit || (!dirty && !saving && !picking && !locating && !draftBusy),
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) leave();
    },
    child: Scaffold(
      appBar: AppBar(title: Text(groupUpdate ? 'Update linked group' : 'Update report status')),
      body: SafeArea(
        child: Form(
          key: form,
          onChanged: () {
            if (!dirty) setState(() => dirty = true);
          },
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Section(
                      r.reference,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.title,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text((r.team ?? 'Unassigned') + ' · ' + r.deadline),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              StatusBadge(r.status),
                              if (r.priority != null) StatusBadge(r.priority!),
                              if (r.overdue) const StatusBadge('Overdue'),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (groupUpdate)
                      Section(
                        'Active linked reports',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('One update applies to every listed report. Verify that all describe the same issue before resolving. Optional completion evidence is shared.'),
                            for (final item in widget.linked)
                              Text('${item.reference} · ${item.title}'),
                          ],
                        ),
                      ),
                    if (!groupUpdate)
                    Section(
                      'Local status draft',
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Only the status selection is saved; remarks, GPS, photos and confirmations are not persisted.',
                          ),
                          Wrap(
                            spacing: 8,
                            children: [
                              OutlinedButton(
                                onPressed:
                                    saving || draftBusy || picking || locating
                                    ? null
                                    : () => localDraft(false),
                                child: const Text('Save selection'),
                              ),
                              TextButton(
                                onPressed:
                                    saving || draftBusy || picking || locating
                                    ? null
                                    : () => localDraft(true),
                                child: const Text('Restore selection'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Section(
                      'Action',
                      Column(
                        children: [
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(
                                value: false,
                                label: Text('Progress'),
                                icon: Icon(Icons.update),
                              ),
                              ButtonSegment(
                                value: true,
                                label: Text('Resolve'),
                                icon: Icon(Icons.check_circle_outline),
                              ),
                            ],
                            selected: {resolve},
                            onSelectionChanged: saving || locating
                                ? null
                                : (v) => setState(() {
                                    resolve = v.first;
                                    dirty = true;
                                    if (!resolve) {
                                      image = null;
                                      preview = null;
                                      scopeChecked = false;
                                      outcomeChecked = false;
                                      proximityNote = null;
                                    }
                                  }),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            resolve
                                ? 'Mark the issue as completed. This is the final status.'
                                : 'Record a maintenance update without closing the report.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: remarks,
                      enabled: !saving,
                      maxLines: 5,
                      maxLength: resolve ? 750 : 1000,
                      decoration: InputDecoration(
                        labelText: resolve
                            ? 'Completion remarks'
                            : 'Progress remarks',
                      ),
                      validator: (v) {
                        final length = v?.trim().length ?? 0;
                        if (length < 3) return 'Enter meaningful remarks';
                        if (length > (resolve ? 750 : 1000)) {
                          return 'Shorten the remarks';
                        }
                        return null;
                      },
                    ),
                    if (resolve)
                      Section(
                        'Completion verification',
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Confirm the outcome with the responsible '
                              'department or actual inspection.',
                            ),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(groupUpdate ? 'I reviewed every linked issue' : 'I reviewed the original issue'),
                              value: scopeChecked,
                              onChanged: saving
                                  ? null
                                  : (value) => setState(() {
                                      scopeChecked = value ?? false;
                                      dirty = true;
                                    }),
                            ),
                            CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(groupUpdate ? 'I confirmed completion for every linked report' : 'I confirmed completion'),
                              value: outcomeChecked,
                              onChanged: saving
                                  ? null
                                  : (value) => setState(() {
                                      outcomeChecked = value ?? false;
                                      dirty = true;
                                    }),
                            ),
                            if (!groupUpdate) ...[
                            const Divider(),
                            const Text(
                              'Optional GPS comparison. Only approximate '
                              'distance and accuracy are added to remarks '
                              'if submitted; device coordinates are not saved.',
                            ),
                            OutlinedButton.icon(
                              onPressed: saving || locating
                                  ? null
                                  : checkProximity,
                              icon: const Icon(Icons.my_location),
                              label: Text(
                                locating
                                    ? 'Comparing…'
                                    : 'Compare GPS location',
                              ),
                            ),
                            if (proximityNote != null) ...[
                              Text(proximityNote!),
                              TextButton(
                                onPressed: saving || locating
                                    ? null
                                    : () => setState(() {
                                        proximityNote = null;
                                        dirty = true;
                                      }),
                                child: const Text('Remove GPS comparison'),
                              ),
                            ],
                            ],
                          ],
                        ),
                      ),
                    if (resolve)
                      Section(
                        'Completion evidence (optional)',
                        Column(
                          children: [
                            if (preview != null) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.memory(
                                  preview!,
                                  height: 180,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              TextButton(
                                onPressed: saving
                                    ? null
                                    : () => setState(() {
                                        image = null;
                                        preview = null;
                                        dirty = true;
                                      }),
                                child: const Text('Remove image'),
                              ),
                            ],
                            Wrap(
                              spacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: saving || picking
                                      ? null
                                      : () => pick(ImageSource.camera),
                                  icon: const Icon(Icons.photo_camera_outlined),
                                  label: const Text('Camera'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: saving || picking
                                      ? null
                                      : () => pick(ImageSource.gallery),
                                  icon: const Icon(
                                    Icons.photo_library_outlined,
                                  ),
                                  label: const Text('Gallery'),
                                ),
                              ],
                            ),
                            const Text('JPEG, PNG or WebP · Maximum 5 MiB'),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              ActionFooter(
                children: [
                  FilledButton(
                    onPressed: saving || picking || locating || draftBusy
                        ? null
                        : save,
                    child: Text(
                      saving
                          ? 'Saving...'
                          : resolve
                          ? (groupUpdate ? 'Resolve all linked reports' : 'Resolve report')
                          : (groupUpdate ? 'Record group progress' : 'Record progress'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
