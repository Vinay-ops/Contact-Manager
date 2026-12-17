import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';

import 'package:contacts_manager/data/contact_data_sources.dart';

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
}
