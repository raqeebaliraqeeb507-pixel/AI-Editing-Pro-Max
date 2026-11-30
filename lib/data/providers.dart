import 'models/template.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'models/export_grant.dart';
import 'models/template.dart';
import 'repositories/quota_repository.dart';
import 'repositories/template_repository.dart';

final supabaseProvider = Provider<SupabaseClient>((_) => Supabase.instance.client);

final quotaRepoProvider =
    Provider((ref) => QuotaRepository(ref.watch(supabaseProvider)));
final templateRepoProvider =
    Provider((ref) => TemplateRepository(ref.watch(supabaseProvider)));

/// Live quota for the badge on Home and the export sheet.
final quotaProvider = FutureProvider.autoDispose<QuotaState>(
    (ref) => ref.watch(quotaRepoProvider).fetchQuota());

// ---- Template feed (paged, searchable) ----------------------------------

class FeedState {
  final List<VideoTemplate> items;
  final bool loading;
  final bool hasMore;
  final String sort;
  final String query;
  final String? tag;
  final Object? error;
  const FeedState({
    this.items = const [],
    this.loading = false,
    this.hasMore = true,
    this.sort = 'trending',
    this.query = '',
    this.tag,
    this.error,
  });

  FeedState copyWith({
    List<VideoTemplate>? items,
    bool? loading,
    bool? hasMore,
    String? sort,
    String? query,
    Object? tag = _keep,
    Object? error,
  }) =>
      FeedState(
        items: items ?? this.items,
        loading: loading ?? this.loading,
        hasMore: hasMore ?? this.hasMore,
        sort: sort ?? this.sort,
        query: query ?? this.query,
        tag: identical(tag, _keep) ? this.tag : tag as String?,
        error: error,
      );
  static const _keep = Object();
}

class FeedController extends StateNotifier<FeedState> {
  final TemplateRepository _repo;
  int _page = 0;
  FeedController(this._repo) : super(const FeedState()) {
    loadMore();
  }

  Future<void> loadMore() async {
    if (state.loading || !state.hasMore) return;
    state = state.copyWith(loading: true, error: null);
    try {
      final next = await _repo.fetchFeed(
          page: _page, sort: state.sort, query: state.query, tag: state.tag);
      _page++;
      state = state.copyWith(
        items: [...state.items, ...next],
        loading: false,
        hasMore: next.length == TemplateRepository.pageSize,
      );
    } catch (e) {
      state = state.copyWith(loading: false, error: e);
    }
  }

  Future<void> refresh({String? sort, String? query, Object? tag = FeedState._keep}) {
    _page = 0;
    state = FeedState(
      sort: sort ?? state.sort,
      query: query ?? state.query,
      tag: identical(tag, FeedState._keep) ? state.tag : tag as String?,
    );
    return loadMore();
  }
}

final feedProvider = StateNotifierProvider<FeedController, FeedState>(
    (ref) => FeedController(ref.watch(templateRepoProvider)));
