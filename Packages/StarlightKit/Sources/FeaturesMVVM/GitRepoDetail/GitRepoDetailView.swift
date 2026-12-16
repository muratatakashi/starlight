import DesignSystem
import Domain
import SwiftUI

/// 詳細の画面
///
/// 上から、オーナー（アバターと名前）、リポジトリ名とスター数、言語とフォーク数、トピック、説明、似ているリポジトリ。
/// 右下にスターのボタンを浮かべる。アバターをタップすると全画面表示になる（`OwnerAvatarButton`）
public struct GitRepoDetailView: View {
    @State private var _viewModel: GitRepoDetailViewModel
    /// ログインが要るときに呼ぶ。ログインのシートはルート画面が出す
    private let _onSignInRequired: () -> Void
    /// 本文のリポジトリ名がスクロールで隠れたか。隠れたら、ナビゲーションバーにリポジトリ名を出す
    @State private var _isTitleScrolledAway = false
    @Environment(\.dynamicTypeSize) private var _dynamicTypeSize
    /// 本文の下に取る余白。スターのボタン（直径 56pt）・その外側の余白（24pt）・すき間（8pt）の合計で、
    /// ボタンと同じく `.title2` に合わせて大きくする（大きな文字で、最後の要素がボタンに隠れないように）
    @ScaledMetric(relativeTo: .title2) private var _bottomClearance: CGFloat = 88

    /// - Parameters:
    ///   - id: 出すリポジトリの id
    ///   - dependencies: 詳細が使う依存
    ///   - onSignInRequired: スターにログインが要るときに呼ぶ
    public init(id: GitRepoID, dependencies: GitRepoDetailDependencies, onSignInRequired: @escaping () -> Void) {
        self.init(viewModel: dependencies.makeViewModel(id: id), onSignInRequired: onSignInRequired)
    }

    init(viewModel: GitRepoDetailViewModel, onSignInRequired: @escaping () -> Void = {}) {
        self.__viewModel = State(initialValue: viewModel)
        self._onSignInRequired = onSignInRequired
    }

    public var body: some View {
        if let gitRepo = self._viewModel.gitRepo {
            self._content(gitRepo)
        } else {
            ContentUnavailableView {
                Label {
                    Text("detail.notFound.title", bundle: .module)
                } icon: {
                    Image(systemName: "book.closed")
                }
            }
        }
    }

    private func _content(_ gitRepo: GitRepo) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                self._header(gitRepo)
                self._info(gitRepo)
                self._topics(gitRepo.topics)
                self._description(gitRepo.description)
                self._similarGitRepos
            }
            .padding()
            // スターのボタンに最後の要素が隠れないよう、下に余白を取る
            .padding(.bottom, self._bottomClearance)
        }
        .overlay(alignment: .bottomTrailing) {
            FloatingStarButton(isStarred: gitRepo.isStarred) {
                Task {
                    await self._viewModel.toggleStar()
                }
            }
            .accessibilityIdentifier("detail.starButton")
            // 標準の余白（16pt）だと画面の角の丸みとホームインジケーターに近く、押しづらい。少し内側に寄せる
            .padding(24)
        }
        .sensoryFeedback(.impact, trigger: self._viewModel.starToggleCount)
        .onChange(of: self._viewModel.signInRequestCount) {
            self._onSignInRequired()
        }
        .alert(
            Text("detail.starFailed.title", bundle: .module),
            isPresented: self._isShowingAlert,
            presenting: self._viewModel.alertError
        ) { _ in
            Button {
                self._viewModel.alertError = nil
            } label: {
                Text("common.ok", bundle: .module)
            }
        } message: { error in
            Text(error.message)
        }
        // 戻るボタンのラベルと読み上げに使うので、タイトルは常に設定する。
        // ナビゲーションバーの表示は、本文のリポジトリ名と 2 回並ばないよう、リポジトリ名が隠れてから出す
        .navigationTitle(gitRepo.fullName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            self._scrolledTitle(gitRepo.fullName)
        }
    }

    /// ナビゲーションバーのリポジトリ名。本文のリポジトリ名がスクロールで隠れている間だけ見せる
    private func _scrolledTitle(_ fullName: String) -> some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Text(fullName)
                .font(.headline)
                .lineLimit(1)
                .opacity(self._isTitleScrolledAway ? 1 : 0)
                .accessibilityHidden(!self._isTitleScrolledAway)
        }
    }

    /// オーナー（アバターと名前）、リポジトリ名とスター数（右上）
    ///
    /// アクセシビリティサイズの文字では、横に並べるとリポジトリ名が途中で折り返すので、縦に並べる
    private func _header(_ gitRepo: GitRepo) -> some View {
        let titleLayout =
            self._dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                OwnerAvatarButton(url: gitRepo.owner.avatarURL, login: gitRepo.owner.login)
                Text(gitRepo.owner.login)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(
                        Text("detail.owner.accessibilityLabel \(gitRepo.owner.login)", bundle: .module)
                    )
            }
            titleLayout {
                Text(Self._name(of: gitRepo))
                    .font(.title.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                    .onScrollVisibilityChange { isVisible in
                        withAnimation(.easeInOut(duration: 0.2)) {
                            self._isTitleScrolledAway = !isVisible
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                StarBadge(count: gitRepo.starCount, isStarred: gitRepo.isStarred)
            }
        }
    }

    /// `owner/name` の `name` の部分。オーナーはすぐ上に出すので、見出しには名前だけを出す
    private static func _name(of gitRepo: GitRepo) -> String {
        gitRepo.fullName.split(separator: "/").last.map(String.init) ?? gitRepo.fullName
    }

    /// 言語とフォーク数。言語が分からないリポジトリでは、フォーク数だけを出す
    private func _info(_ gitRepo: GitRepo) -> some View {
        let layout =
            self._dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            if let language = gitRepo.language {
                Label {
                    Text(verbatim: language)
                } icon: {
                    Image(systemName: "chevron.left.forwardslash.chevron.right")
                }
                .accessibilityLabel(Text("detail.language.accessibilityLabel \(language)", bundle: .module))
            }
            Label {
                Text(verbatim: gitRepo.forksCount.formatted())
                    .monospacedDigit()
            } icon: {
                Image(systemName: "arrow.triangle.branch")
            }
            .accessibilityLabel(Text("detail.forks.accessibilityLabel \(gitRepo.forksCount)", bundle: .module))
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }

    /// トピック。横にスクロールするタグで並べる。読み上げは 1 つにまとめる
    @ViewBuilder private func _topics(_ topics: [String]) -> some View {
        if !topics.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(topics, id: \.self) { topic in
                        Text(verbatim: topic)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.tint)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.tint.opacity(0.12), in: .capsule)
                    }
                }
            }
            .scrollIndicators(.hidden)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                Text("detail.topics.accessibilityLabel \(topics.joined(separator: "、"))", bundle: .module)
            )
        }
    }

    /// 説明。無いリポジトリでは「説明はありません」と出す
    @ViewBuilder private func _description(_ description: String?) -> some View {
        if let description, !description.isEmpty {
            Text(verbatim: description)
                .font(.body)
        } else {
            Text("detail.noDescription", bundle: .module)
                .font(.body)
                .foregroundStyle(.secondary)
        }
    }

    /// 似ているリポジトリ。タップするとその詳細へ遷移する（iPad では詳細カラムの中で積む）
    @ViewBuilder private var _similarGitRepos: some View {
        let similarGitRepos = self._viewModel.similarGitRepos
        if !similarGitRepos.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("detail.similar", bundle: .module)
                    .font(.title3.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                ForEach(similarGitRepos) { similar in
                    NavigationLink(value: similar.id) {
                        GitRepoRow(
                            fullName: similar.fullName,
                            avatarURL: similar.owner.avatarURL,
                            starCount: similar.starCount,
                            isStarred: similar.isStarred
                        )
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(.fill.quaternary, in: .rect(cornerRadius: 12))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("detail.similar.\(similar.id.rawValue)")
                }
            }
        }
    }

    private var _isShowingAlert: Binding<Bool> {
        Binding(
            get: { self._viewModel.alertError != nil },
            set: { isShowing in
                if !isShowing {
                    self._viewModel.alertError = nil
                }
            }
        )
    }
}

#if DEBUG
    #Preview {
        let repository = PreviewGitRepoRepository()
        NavigationStack {
            GitRepoDetailView(
                viewModel: GitRepoDetailViewModel(
                    id: GitRepoID(1),
                    repository: repository,
                    toggleStar: LiveToggleStarUseCase(
                        authRepository: PreviewAuthRepository(state: .signedIn(nil)),
                        gitRepoRepository: repository
                    )
                )
            )
        }
        .task {
            _ = try? await repository.search(.default)
        }
    }

    #Preview("見つからない") {
        let repository = PreviewGitRepoRepository()
        NavigationStack {
            GitRepoDetailView(
                viewModel: GitRepoDetailViewModel(
                    id: GitRepoID(99),
                    repository: repository,
                    toggleStar: LiveToggleStarUseCase(
                        authRepository: PreviewAuthRepository(),
                        gitRepoRepository: repository
                    )
                )
            )
        }
    }
#endif
