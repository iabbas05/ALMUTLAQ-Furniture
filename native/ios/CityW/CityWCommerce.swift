import SwiftUI

struct CityWLiveShop: View {
    struct Product: Decodable, Identifiable {
        struct Picture: Decodable { let thumbnail: String; let src: String? }
        struct Prices: Decodable {
            let price: String
            let regular_price: String?
            let currency_minor_unit: Int
            let currency_code: String
        }
        let id: Int
        let name: String
        let sku: String?
        let images: [Picture]
        let prices: Prices
        let is_in_stock: Bool
        let is_purchasable: Bool
        let type: String
        let on_sale: Bool?
        var displayName: String { name.replacingOccurrences(of: "&amp;", with: "&") }
        var purchasable: Bool { is_purchasable && is_in_stock && type == "simple" }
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
                        NavigationLink(product.displayName) { CityWLiveProductDetail(product: product) }
                        if let price = product.price {
                            HStack {
                                Text(price).font(.headline)
                                if product.on_sale == true, let regular = product.regularPrice, regular != price {
                                    Text(regular).strikethrough().foregroundStyle(.secondary)
                                }
                            }
                        }
                        if product.purchasable {
                            CityWAddToCart(id: product.id)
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
            } else if products.isEmpty { Text("ما لقينا منتجات مطابقة.") }
            else if more { Button("عرض المزيد") { loading = true; page += 1 } }
        }
        .navigationTitle("تسوّق")
        .searchable(text: $query, prompt: "ابحث عن منتج")
        .onSubmit(of: .search) { startSearch(query) }
        .onChange(of: query) { _, value in if value.isEmpty { startSearch("") } }
        .toolbar { CityWCartButton() }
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

private struct CityWLiveProductDetail: View {
    let product: CityWLiveShop.Product
    @State private var quantity = 1
    @State private var showAR = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if !product.images.isEmpty {
                    TabView {
                        ForEach(Array(product.images.enumerated()), id: \.offset) { _, picture in
                            AsyncImage(url: URL(string: picture.src ?? picture.thumbnail)) { image in
                                image.resizable().scaledToFit()
                            } placeholder: { ProgressView() }
                        }
                    }.tabViewStyle(.page).frame(height: 300)
                }
                Text(product.displayName).font(.title2.bold())
                HStack {
                    if let price = product.price { Text(price).font(.title3.bold()) }
                    if product.on_sale == true, let regular = product.regularPrice, regular != product.price {
                        Text(regular).strikethrough().foregroundStyle(.secondary)
                    }
                }
                if let sku = product.sku, !sku.isEmpty { LabeledContent("رقم المنتج", value: sku) }
                Label(product.is_in_stock ? "متوفر" : "غير متوفر", systemImage: "shippingbox")
                if product.purchasable {
                    Stepper("الكمية: " + quantity.formatted(), value: $quantity, in: 1...99)
                    CityWAddToCart(id: product.id, quantity: quantity).buttonStyle(.borderedProminent)
                } else if product.is_in_stock {
                    Text("اختيار متغيرات هذا المنتج قيد الربط.").foregroundStyle(.secondary)
                }
                if let model = product.sku.flatMap(CityWProduct.product) {
                    Button("جرّب في غرفتك") { showAR = true }.buttonStyle(.bordered)
                        .fullScreenCover(isPresented: $showAR) { CityWARScreen(product: model) }
                }
            }.padding()
        }.background(CityWDesign.paper)
            .navigationTitle("تفاصيل المنتج").navigationBarTitleDisplayMode(.inline)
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
