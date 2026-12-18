import 'package:openkey/src/src.dart';

abstract class UseCase<RT, PT> {
  FutureFailureOr<RT> call(PT params);
}

abstract class UseCaseStream<RT, PT> {
  Stream<RT> call(PT params);
}

abstract class UseCaseNoParams<RT> {
  FutureFailureOr<RT> call();
}
