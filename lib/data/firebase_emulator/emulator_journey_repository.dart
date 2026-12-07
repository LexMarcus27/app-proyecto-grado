import 'dart:async';

import '../../domain/auth/user_role.dart';
import '../../domain/journey/journey.dart';
import '../../domain/repositories/repositories.dart';
import 'emulator_auth.dart';
import 'emulator_client.dart';

/// Read-only views of authorized associations over the PCS's private local
/// map. Cloud views are never written into local preferences.
final class EmulatorJourneyRepository implements JourneyRepository {
  EmulatorJourneyRepository(
    this._local,
    this._client,
    this._auth, {
    required this.uid,
    required this.role,
    this.refreshInterval = const Duration(seconds: 1),
  }) {
    _changes = StreamController<JourneyState>.broadcast(
      onListen: _start,
      onCancel: _stop,
    );
  }

  final JourneyRepository _local;
  final EmulatorClient _client;
  final EmulatorAuth _auth;
  final String uid;
  final UserRole role;
  final Duration refreshInterval;

  late final StreamController<JourneyState> _changes;
  final Set<String> _projectedIds = {};
  JourneyState? _value;
  Future<JourneyState>? _refreshing;
  Timer? _poll;
  bool _disposed = false;

  JourneyState get _empty => emptyJourney.copyWith(
    pcsId: role == UserRole.pcs ? uid : '',
    clearPcsName: true,
  );

  bool _isCurrent(EmulatorIdentity identity) =>
      !_disposed && _auth.isCurrent(identity);

  @override
  JourneyState? get currentOrNull =>
      _auth.identityFor(uid, role) == null ? null : _value;

  @override
  Stream<JourneyState> watchJourney() => Stream.multi((sink) {
    sink.add(currentOrNull ?? _empty);
    final subscription = _changes.stream.listen(sink.add, onDone: sink.close);
    sink.onCancel = subscription.cancel;
  });

  void _start() {
    _poll = Timer.periodic(refreshInterval, (_) => unawaited(loadJourney()));
    unawaited(loadJourney());
  }

  void _stop() {
    _poll?.cancel();
    _poll = null;
  }

  @override
  Future<JourneyState> loadJourney() =>
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);

  Future<JourneyState> _refresh() async {
    final identity = _auth.identityFor(uid, role);
    if (identity == null || _disposed) return _publish(_empty);
    var local = _empty;
    try {
      if (role == UserRole.pcs) local = await _local.loadJourney();
      if (!_isCurrent(identity) || !await _auth.validate(identity)) {
        return _publish(_empty);
      }
      final index = await _client.associations(
        identityField: role == UserRole.pcs ? 'pcsId' : 'caregiverId',
        uid: uid,
        token: identity.token,
      );
      final links = await _loadLinks(index, identity);
      if (!_isCurrent(identity)) return _empty;
      return _publish(_combine(local, links));
    } on Exception {
      // With no server response, keep the private local map available and
      // remove all cloud views. The caregiver has no private local map.
      return _publish(
        _isCurrent(identity) ? _combine(local, const []) : _empty,
      );
    } on TypeError {
      return _publish(
        _isCurrent(identity) ? _combine(local, const []) : _empty,
      );
    }
  }

  Future<List<_Link>> _loadLinks(
    List<EmulatorDocument> index,
    EmulatorIdentity identity,
  ) async {
    final links = <_Link>[];
    index.sort((left, right) => left.id.compareTo(right.id));
    for (final entry in index) {
      if (!_isCurrent(identity)) break;
      try {
        final view = await _client.document(
          'associationViews',
          entry.id,
          identity.token,
        );
        final link = _Link.fromDocuments(entry, view, uid: uid, role: role);
        if (link == null) continue;
        links.add(link);
        if (role == UserRole.cuidador) break;
      } on EmulatorRequestException catch (error) {
        if (!error.accessDenied && error.statusCode != 404) rethrow;
        // The association may have changed between the query and the get.
      }
    }
    return links;
  }

  JourneyState _combine(JourneyState local, List<_Link> links) {
    final persons = <String, NetworkPerson>{
      for (final person in local.people) person.id: person,
    };
    final associations = <CareAssociation>[];
    for (final link in links) {
      final association = link.association;
      _projectedIds.add(association.personId);
      persons[association.personId] = link.person;
      associations.add(association);
    }
    return local.copyWith(
      pcsId: role == UserRole.cuidador && links.isNotEmpty
          ? links.first.association.pcsId
          : local.pcsId,
      pcsName: role == UserRole.cuidador && links.isNotEmpty
          ? links.first.pcsName
          : local.pcsName,
      people: persons.values.toList(),
      associations: associations,
    );
  }

  JourneyState _publish(JourneyState next) {
    if (!_disposed && _value != next) {
      _value = next;
      _changes.add(next);
    }
    return next;
  }

  @override
  Future<void> save(JourneyState journey) async {
    final identity = _auth.identityFor(uid, role);
    if (role != UserRole.pcs ||
        identity == null ||
        !_isCurrent(identity) ||
        journey.pcsId != uid) {
      throw StateError('No se puede modificar el mapa de esta cuenta');
    }
    final local = await _local.loadJourney();
    if (!_isCurrent(identity)) throw StateError('La sesión cambió');
    final people = [
      for (final person in journey.people)
        if (!_projectedIds.contains(person.id)) person,
      // A coinciding local record is retained independently of the cloud view.
      for (final person in local.people)
        if (_projectedIds.contains(person.id)) person,
    ];
    await _local.save(
      JourneyState(
        pcsId: uid,
        pcsName: local.pcsName,
        mapStarted: journey.mapStarted,
        mapGenerated: journey.mapGenerated,
        people: people,
        selectedPersonId:
            people.any((person) => person.id == journey.selectedPersonId)
            ? journey.selectedPersonId
            : null,
        associations: const [],
        onboardingStatus: journey.onboardingStatus,
        onboardingWelcomeShown: journey.onboardingWelcomeShown,
        activityInProgress: journey.activityInProgress,
        dailyCheckInPending: journey.dailyCheckInPending,
      ),
    );
    await loadJourney();
  }

  @override
  Future<void> updateAssociations(List<CareAssociation> associations) =>
      Future.error(UnsupportedError('Las asociaciones son de solo lectura'));

  @override
  Future<void> updateInvitationStatus(
    String personId,
    InvitationStatus status,
  ) => Future.error(UnsupportedError('Las invitaciones son de solo lectura'));

  @override
  Future<void> resetDemo() => Future.error(
    UnsupportedError('El recorrido autenticado no usa la demo local'),
  );

  void dispose() {
    _disposed = true;
    _stop();
    _value = null;
    unawaited(_changes.close());
  }
}

final class _Link {
  const _Link(this.association, this.person, this.pcsName);
  final CareAssociation association;
  final NetworkPerson person;
  final String pcsName;

  static _Link? fromDocuments(
    EmulatorDocument index,
    EmulatorDocument view, {
    required String uid,
    required UserRole role,
  }) {
    final pcsId = view.string('pcsId');
    final caregiverId = view.string('caregiverId');
    final personId = view.string('personId');
    final pcsName = view.string('pcsName');
    final caregiverName = view.string('caregiverName');
    if (pcsId == null ||
        caregiverId == null ||
        personId == null ||
        pcsName == null ||
        caregiverName == null ||
        (role == UserRole.pcs ? pcsId : caregiverId) != uid ||
        view.string('associationId') != index.id ||
        pcsId != index.string('pcsId') ||
        caregiverId != index.string('caregiverId') ||
        personId != index.string('personId')) {
      return null;
    }
    return _Link(
      CareAssociation(
        id: index.id,
        pcsId: pcsId,
        personId: personId,
        caregiverId: caregiverId,
        active: true,
      ),
      NetworkPerson(
        id: personId,
        name: caregiverName,
        caregiverId: caregiverId,
        answers: List<int?>.filled(18, null),
        status: PersonStatus.pending,
        invitationStatus: InvitationStatus.accepted,
      ),
      pcsName,
    );
  }
}
