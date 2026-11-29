import SwiftUI
import WebKit

struct CityWCommercePage: View {
    let title: String
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var failed = false
    @State private var loading = true
    @State private var page = UUID()
    @State private var retryURL: URL?

    var body: some View {
        NavigationStack {
            ZStack {
                MerchantWebView(url: retryURL ?? url, loading: $loading, failed: $failed)
                    .id(page)
                if failed {
                    ContentUnavailableView {
                        Label("تعذّر الاتصال بالمتجر", systemImage: "wifi.exclamationmark")
                    } actions: {
                        Button("العودة للمتجر") { retryURL = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.contains { $0.name == "add-to-cart" } == true ? CityWStore.cart : url
                            failed = false; loading = true; page = UUID() }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(.background)
                } else if loading { ProgressView().padding().background(.regularMaterial, in: Capsule()) }
            }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("إغلاق") { dismiss() } } }
        }
    }
}

private struct MerchantWebView: UIViewRepresentable {
    let url: URL
    @Binding var loading: Bool
    @Binding var failed: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: config)
        view.allowsBackForwardNavigationGestures = true
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        // Retry from a read-only screen, so a network failure cannot repeat an add.
        view.load(URLRequest(url: url))
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let parent: MerchantWebView
        init(_ parent: MerchantWebView) { self.parent = parent }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            parent.loading = false
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { parent.loading = false; parent.failed = true }
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { parent.loading = false; parent.failed = true }
        }
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil, navigationAction.request.url?.scheme == "https" {
                webView.load(navigationAction.request)
            }
            return nil
        }
    }
}

struct CityWLiveShop: View {
    struct Product: Decodable, Identifiable {
        struct Picture: Decodable { let thumbnail: String }
        struct Prices: Decodable {
            let price: String
            let regular_price: String?
            let currency_minor_unit: Int
            let currency_code: String
        }
        let id: Int
        let name: String
        let permalink: URL
        let images: [Picture]
        let prices: Prices
        let is_in_stock: Bool
        let is_purchasable: Bool
        let type: String
        let on_sale: Bool?
        var regularPrice: String? { formattedPrice(prices.regular_price) }
        var price: String? { formattedPrice(prices.price) }
        private func formattedPrice(_ amount: String?) -> String? {
            guard let amount, let value = Double(amount) else { return nil }
            return (value / pow(10, Double(prices.currency_minor_unit))).formatted(.currency(code: prices.currency_code))
        }
    }
    @State private var query = ""
    @State private var committed = ""
    @State private var products: [Product] = []
    @State private var page = 1
    @State private var more = false
    @State private var failed = false
    @State private var loading = true
    @State private var retry = 0
    @State private var offersOnly = false
    private struct Request: Equatable { let search: String; let page: Int; let retry: Int; let offersOnly: Bool }

    var body: some View {
        List {
            Toggle("العروض فقط", isOn: $offersOnly)
                .onChange(of: offersOnly) { _, _ in startSearch(query) }
            ForEach(products) { product in
                HStack(alignment: .top, spacing: 12) {
                    AsyncImage(url: product.images.first.flatMap { URL(string: $0.thumbnail) }) { image in
                        image.resizable().scaledToFit()
                    } placeholder: { Color.secondary.opacity(0.08) }
                    .frame(width: 88, height: 88)
                    VStack(alignment: .leading, spacing: 7) {
                        CityWStoreButton(title: product.name.replacingOccurrences(of: "&amp;", with: "&"),
                                         icon: "tag", url: product.permalink)
                        if let price = product.price {
                            HStack {
                                Text(price).font(.headline)
                                if product.on_sale == true, let regular = product.regularPrice, regular != price {
                                    Text(regular).strikethrough().foregroundStyle(.secondary)
                                }
                            }
                        }
                        if product.is_purchasable && product.is_in_stock && product.type == "simple",
                           let url = CityWStore.add(id: product.id, quantity: 1) {
                            CityWStoreButton(title: "أضف إلى السلة", icon: "cart.badge.plus", url: url)
                                .buttonStyle(.borderedProminent)
                        } else {
                            Text(product.is_in_stock ? "التفاصيل والخيارات" : "غير متوفر").font(.caption)
                        }
                    }
                }.buttonStyle(.borderless).padding(.vertical, 4)
            }
            if loading { ProgressView("تحميل المنتجات") }
            else if failed {
                Text("تعذّر تحميل المنتجات.")
                Button("إعادة المحاولة") { retry += 1 }
                CityWStoreButton(title: "فتح الكتالوج", icon: "bag", url: CityWStore.shop)
            } else if products.isEmpty { Text("ما لقينا منتجات مطابقة.") }
            else if more { Button("عرض المزيد") { loading = true; page += 1 } }
        }
        .navigationTitle("تسوّق")
        .searchable(text: $query, prompt: "ابحث عن منتج")
        .onSubmit(of: .search) { startSearch(query) }
        .onChange(of: query) { _, value in if value.isEmpty { startSearch("") } }
        .toolbar { CityWStoreButton(title: "السلة", icon: "cart", url: CityWStore.cart) }
        .task(id: Request(search: committed, page: page, retry: retry, offersOnly: offersOnly)) { await load() }
    }

    private func startSearch(_ text: String) {
        page = 1; committed = text.trimmingCharacters(in: .whitespacesAndNewlines); retry += 1
        products = []; more = false; loading = true
    }

    @MainActor private func load() async {
        loading = true; failed = false
        let endpoint = CityWStore.root.appendingPathComponent("wp-json/wc/store/v1/products")
        var parts = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        parts.queryItems = [.init(name: "page", value: String(page)), .init(name: "per_page", value: "20"),
                            .init(name: "lang", value: "ar"), .init(name: "search", value: committed)]
        if offersOnly { parts.queryItems?.append(.init(name: "on_sale", value: "true")) }
        do {
            var request = URLRequest(url: parts.url!)
            request.setValue("Mozilla/5.0 (iPhone) CityW/0.6", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw URLError(.badServerResponse) }
            let rows = try JSONDecoder().decode([Product].self, from: data)
            try Task.checkCancellation()
            let known = page == 1 ? Set<Int>() : Set(products.map(\.id))
            products = (page == 1 ? [] : products) + rows.filter { !known.contains($0.id) }
            more = http.value(forHTTPHeaderField: "X-WP-TotalPages").flatMap(Int.init).map { page < $0 } ?? (rows.count == 20)
        } catch { if Task.isCancelled { return }; failed = true }
        loading = false
    }
}

struct CityWDemoAccount: View {
    @State private var email = "qa@cityw.example"
    @State private var code = ""
    @State private var coupon = ""
    @State private var codeRequested = false
    @State private var verified = false
    @State private var feedback = ""

    var body: some View {
        Form {
            Section("حساب تجريبي على الجهاز") {
                Text("اختبار محلي. الرمز يظهر هنا والخصم ما ينطبق على الطلبات الفعلية.")
                if verified {
                    Label("تم التحقق من الحساب التجريبي", systemImage: "checkmark.seal")
                    TextField("كود الخصم", text: $coupon).textInputAutocapitalization(.characters)
                    Button("جرّب الكود") {
                        feedback = coupon.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "CITYWDEMO10"
                            ? "تم تطبيق خصم تجريبي ١٠٪" : "الكود التجريبي غير صحيح"
                    }
                } else {
                    TextField("الإيميل التجريبي", text: $email)
                        .textInputAutocapitalization(.never).keyboardType(.emailAddress)
                    Button("إظهار رمز التجربة") { codeRequested = true; feedback = "" }
                        .disabled(email.lowercased() != "qa@cityw.example")
                    if codeRequested {
                        Text("رمز التجربة: 482731")
                        TextField("رمز التحقق", text: $code).keyboardType(.numberPad)
                        Button("تحقق") {
                            verified = code == "482731"
                            feedback = verified ? "" : "رمز التحقق غير صحيح"
                        }
                    }
                }
                if !feedback.isEmpty { Text(feedback) }
            }
        }.navigationTitle("اختبار الحساب والخصم")
    }
}
