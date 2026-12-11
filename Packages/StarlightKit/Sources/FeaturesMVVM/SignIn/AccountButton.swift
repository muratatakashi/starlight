import Domain
import SwiftUI

/// ナビゲーションバーのアカウントのボタン。ログインしていなければログインのシートを出し、ログインしていればログアウトのメニューを出す
struct AccountButton: View {
    @Bindable private var _viewModel: AccountViewModel

    init(viewModel: AccountViewModel) {
        self.__viewModel = Bindable(viewModel)
    }

    var body: some View {
        switch self._viewModel.state {
        case .signedOut:
            Button {
                self._viewModel.signIn()
            } label: {
                Label {
                    Text("account.signIn", bundle: .module)
                } icon: {
                    Image(systemName: "person.crop.circle")
                }
            }
            .accessibilityIdentifier("account.signIn")
        case .signedIn(let user):
            Menu {
                Section {
                    Button(role: .destructive) {
                        self._viewModel.signOut()
                    } label: {
                        Label {
                            Text("account.signOut", bundle: .module)
                        } icon: {
                            Image(systemName: "rectangle.portrait.and.arrow.right")
                        }
                    }
                } header: {
                    // ユーザーをまだ取れていない（起動直後・オフライン）ときは名前を出さない
                    if let user {
                        Text("account.signedInAs \(user.login)", bundle: .module)
                    }
                }
            } label: {
                Label {
                    Text("account.menu", bundle: .module)
                } icon: {
                    Image(systemName: "person.crop.circle.fill")
                }
            }
            .accessibilityIdentifier("account.menu")
        }
    }
}
