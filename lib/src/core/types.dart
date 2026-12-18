import 'package:openkey/src/src.dart';

typedef FailureOr<T> = Either<AppFailure, T>;
typedef FutureFailureOr<T> = Future<FailureOr<T>>;
