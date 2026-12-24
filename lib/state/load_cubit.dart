import 'package:adp_mobile/core/network/api_client.dart';
import 'package:adp_mobile/core/storage/cache.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// A value on its way: what we have so far, whether we are asking, and what failed.
class Loaded<T> {
  const Loaded({this.data, this.busy = false, this.error});
  final T? data;
  final bool busy;
  final ApiException? error;
}

/// Loads one thing. With a [cacheKey], the last answer opens at once and also without a network.
class LoadCubit<T> extends Cubit<Loaded<T>> {
  LoadCubit(this.fetch, {this.cacheKey, required this.parse}) : super(const Loaded(busy: true));

  /// For data that is never cached.
  LoadCubit.direct(Future<T> Function() source) : this(source, parse: (value) => value as T);

  final Future<dynamic> Function() fetch;
  final T Function(dynamic json) parse;
  final String? cacheKey;

  Future<void> load() async {
    emit(Loaded(data: state.data, busy: true));
    if (state.data == null && cacheKey != null) {
      final cached = await Cache.read(cacheKey!);
      if (cached != null && !isClosed) {
        try {
          emit(Loaded(data: parse(cached), busy: true));
        } catch (_) {
          // Written by an older version of the app: ignored.
        }
      }
    }
    try {
      final json = await fetch();
      final data = parse(json);
      if (isClosed) return;
      emit(Loaded(data: data));
      if (cacheKey != null) await Cache.write(cacheKey!, json);
    } on ApiException catch (error) {
      if (!isClosed) emit(Loaded(data: state.data, error: error));
    }
  }

  void replace(T data) => emit(Loaded(data: data));
}
