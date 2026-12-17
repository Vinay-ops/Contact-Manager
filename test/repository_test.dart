import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';

import 'package:contacts_manager/data/contact_data_sources.dart';
import 'package:contacts_manager/data/contact_errors.dart';
import 'package:contacts_manager/models/contact.dart';

class MockHttpClient extends Mock implements http.Client {}

void main() {
  setUpAll(() {
    registerFallbackValue(Uri.parse('https://example.com'));
  });

  test('repository maps a remote page into immutable contacts', () async {
    final client = MockHttpClient();
    when(() => client.get(any())).thenAnswer(
      (_) async => http.Response(
        '{"users":[{"id":7,"firstName":"Grace","lastName":"Hopper","email":"grace@example.com","phone":"1234567","company":{"name":"Navy","title":"Engineer"},"address":{"address":"Main Street"},"image":"https://example.com/grace.png"}],"total":1}',
        200,
      ),
    );

    final repository = DummyJsonContactRemoteDataSource(client: client);
    final contacts = await repository.fetchPage(skip: 0);

    expect(contacts.single.fullName, 'Grace Hopper');
    expect(contacts.single.company, 'Navy');
    verify(() => client.get(any())).called(1);
  });

  test('repository exposes a friendly network error', () async {
    final client = MockHttpClient();
    when(
      () => client.get(any()),
    ).thenAnswer((_) async => http.Response('', 503));
    final repository = DummyJsonContactRemoteDataSource(client: client);

    expect(
      () => repository.fetchPage(skip: 0),
      throwsA(
        predicate<Object>(
          (error) => error.toString().contains('temporarily unavailable'),
        ),
      ),
    );
  });

  test('remote mutations map create IDs and complete update/delete', () async {
    final client = MockHttpClient();
    when(() => client.post(any(), headers: any(named: 'headers'), body: any(named: 'body'))).thenAnswer((_) async => http.Response('{"id":99}', 201));
    when(() => client.put(any(), headers: any(named: 'headers'), body: any(named: 'body'))).thenAnswer((_) async => http.Response('{}', 200));
    when(() => client.delete(any())).thenAnswer((_) async => http.Response('{}', 200));
    final remote = DummyJsonContactRemoteDataSource(client: client);
    const contact = Contact(id: 'local-1', firstName: 'Ada', lastName: 'Lovelace');
    expect((await remote.create(contact))?.id, 'api_99');
    await remote.update(contact.copyWith(id: 'api_99'));
    await remote.delete(contact.copyWith(id: 'api_99'));
    verify(() => client.post(any(), headers: any(named: 'headers'), body: any(named: 'body'))).called(1);
    verify(() => client.put(any(), headers: any(named: 'headers'), body: any(named: 'body'))).called(1);
    verify(() => client.delete(any())).called(1);
  });

  test('remote timeout becomes a typed timeout failure', () async {
    final client = MockHttpClient();
    when(() => client.get(any())).thenAnswer((_) async {
      await Future<void>.delayed(const Duration(seconds: 9));
      return http.Response('{}', 200);
    });
    final remote = DummyJsonContactRemoteDataSource(client: client);
    expect(() => remote.fetchPage(skip: 0), throwsA(isA<TimeoutFailure>()));
  });

  test('404 update is simulated only for locally-created contacts', () async {
    final client = MockHttpClient();
    when(() => client.put(any(), headers: any(named: 'headers'), body: any(named: 'body'))).thenAnswer((_) async => http.Response('', 404));
    final remote = DummyJsonContactRemoteDataSource(client: client);
    const created = Contact(id: 'api_99', firstName: 'Local', lastName: 'Contact', createdLocally: true);
    await remote.update(created);
    expect(() => remote.update(created.copyWith(createdLocally: false)), throwsA(isA<ServerFailure>()));
  });

  test('remote search uses the DummyJSON search endpoint', () async {
    final client = MockHttpClient();
    when(() => client.get(any())).thenAnswer((_) async => http.Response('{"users":[]}', 200));
    final remote = DummyJsonContactRemoteDataSource(client: client);
    await remote.search(' ali ');
    final captured = verify(() => client.get(captureAny())).captured.single as Uri;
    expect(captured.path, '/users/search');
    expect(captured.queryParameters['q'], ' ali ');
  });
}

