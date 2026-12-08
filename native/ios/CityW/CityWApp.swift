import SwiftUI
import Foundation

enum CityWDesign {
    static let teal = Color(red: 0.02, green: 0.34, blue: 0.34)
    static let paper = Color(red: 0.98, green: 0.97, blue: 0.95)
}

@main
struct CityWApp: App {
    @StateObject private var cart = CityWCart()

    var body: some Scene {
        WindowGroup {
            CityWRoot().environmentObject(cart)
                .tint(CityWDesign.teal)
                .environment(\.layoutDirection, .rightToLeft)
                .environment(\.locale, Locale(identifier: "ar_SA"))
        }
    }
}

struct CityWProduct: Identifiable, Hashable {
    let id: String
    let name: String
    let photo: String
    let category: String
    let width: Double
    let depth: Double
    let height: Double
    let official: Bool

    static let all = [
        Self(id: "23_88_1", name: "كنبة قماش ٣ مقاعد بلون بيج", photo: "cityw-sofa",
             category: "غرف المعيشة", width: 2.30, depth: 1.01, height: 0.78, official: true),
        Self(id: "7_30_629-CENTER", name: "طاولة وسط دائرية من طقم البلوط", photo: "cityw-oak",
             category: "الطاولات", width: 1.10, depth: 1.10, height: 0.45, official: true),
        Self(id: "6_30_142", name: "طاولة تلفزيون Milo", photo: "cityw-milo",
             category: "الطاولات", width: 1.40, depth: 0.40, height: 0.63, official: true),
        Self(id: "DEMO-TABLE", name: "طاولة وسط خشبية", photo: "cityw-table",
             category: "الطاولات", width: 1.01, depth: 0.66, height: 0.37, official: false),
        Self(id: "DEMO-BENCH", name: "طاولة تلفزيون", photo: "cityw-bench",
             category: "غرف المعيشة", width: 1.64, depth: 0.34, height: 0.44, official: false)
    ]

    static func product(_ sku: String) -> Self? { all.first { $0.id == sku } }
    static func preview(_ sku: String) -> Self? { product(sku == "7_30_629" ? "7_30_629-CENTER" : sku) }
}

struct CityWPhoto: View {
    let name: String
    var body: some View {
        if let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
           let bitmap = UIImage(contentsOfFile: url.path) {
            Image(uiImage: bitmap).resizable().scaledToFill()
        } else {
            Image(systemName: "sofa").font(.largeTitle).foregroundStyle(CityWDesign.teal)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(CityWDesign.paper)
        }
    }
}

enum CityWStore {
    static let root = URL(string: "https://cityw.com.sa/")!
    static func id(for product: CityWProduct) -> Int? { product.id == "23_88_1" ? 314057 : nil }
}

struct CityWCartButton: View {
    @EnvironmentObject private var cart: CityWCart
    @State private var presented = false
    var body: some View {
        Button { presented = true } label: {
            Label("السلة", systemImage: "cart")
                .badge(cart.snapshot?.items.reduce(0) { $0 + $1.quantity } ?? 0)
        }.sheet(isPresented: $presented) {
            NavigationStack { CityWCartScreen() }
        }
    }
}

private enum ShopTab: Hashable {
    case home, shop, rooms, favorites, more
}

struct CityWRoot: View {
    @State private var store: CityWSavedRooms?
    @State private var storageError = false
    @State private var tab = ShopTab.home
    @EnvironmentObject private var cart: CityWCart
    @State private var deepLink: CityWProduct?
    @AppStorage("cityw.favorites.v1") private var storedFavorites = ""
    @AppStorage("cityw.bag.v1") private var storedBag = ""


    private var favorites: Set<String> { Set(storedFavorites.split(separator: ",").map(String.init)) }
    private var bag: [String] { storedBag.split(separator: ",").map(String.init) }

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack {
                CityWCatalogue(home: true, favorites: favorites, toggle: toggle,
                               openPlanner: { tab = .rooms }, openShop: { tab = .shop })
            }.tabItem { Label("الرئيسية", systemImage: "house") }.tag(ShopTab.home)
            NavigationStack {
                CityWLiveShop()
            }.tabItem { Label("تسوق", systemImage: "bag") }.tag(ShopTab.shop)
            NavigationStack {
                if let store {
                    CityWRoomsView(store: store)
                } else if storageError {
                    ContentUnavailableView("تعذر فتح غرفك", systemImage: "folder.badge.questionmark",
                                           description: Text("جرّب فتح التطبيق مرة ثانية."))
                } else {
                    ProgressView()
                }
            }.tabItem { Label("تخطيط الغرف", systemImage: "square.on.square") }.tag(ShopTab.rooms)
            NavigationStack {
                List(CityWProduct.all.filter { favorites.contains($0.id) }) { product in
                    NavigationLink(product.name) {
                        CityWProductPage(product: product, favorite: true,
                                         toggle: { toggle(product.id) })
                    }
                }.navigationTitle("المفضلة")
            }.tabItem { Label("المفضلة", systemImage: "heart") }.tag(ShopTab.favorites)
            NavigationStack {
                List {
                    CityWCartButton()
                    NavigationLink("حساب تجريبي") { CityWDemoAccount() }
                    Label("تسجيل الحسابات الفعلية بانتظار تفعيل الربط.", systemImage: "person.crop.circle")
                        .foregroundStyle(.secondary)
                    if !bag.isEmpty {
                        Section("اختياراتك من النسخة السابقة") {
                            ForEach(CityWProduct.all.filter { bag.contains($0.id) }) { product in
                                let quantity = bag.filter { $0 == product.id }.count
                                if let id = CityWStore.id(for: product) {
                                    CityWAddToCart(id: id, quantity: quantity, title: "أضف " + product.name + " × " + String(quantity))
                                } else { Text(product.name + " · نموذج تخطيط") }
                            }
                            Button("مسح قائمة الاختيارات السابقة", role: .destructive) { storedBag = "" }
                        }
                    }
                }.navigationTitle("حسابي")
            }.tabItem { Label("حسابي", systemImage: "person") }.tag(ShopTab.more)
        }
        .task { initializeStore(); if cart.snapshot == nil { await cart.perform() } }
        .onOpenURL { url in
            guard url.scheme == "cityw-demo", url.host == "product" else { return }
            deepLink = CityWProduct.product(url.lastPathComponent)
        }
        .sheet(item: $deepLink) { product in
            NavigationStack {
                CityWProductPage(product: product, favorite: favorites.contains(product.id),
                                 toggle: { toggle(product.id) })
            }
        }
    }

    private func initializeStore() {
        guard store == nil else { return }
        do {
            let folder = try FileManager.default.url(for: .applicationSupportDirectory,
                                                     in: .userDomainMask, appropriateFor: nil, create: true)
            store = try CityWSavedRooms(directory: folder)
            storageError = false
        } catch {
            storageError = true
        }
    }

    private func toggle(_ id: String) {
        var updated = favorites
        if updated.contains(id) { updated.remove(id) } else { updated.insert(id) }
        storedFavorites = updated.sorted().joined(separator: ",")
    }

}
