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
    @State private var category = 0
    @State private var order = "date"
    @State private var grid = true

    private let categories = [(0, "الكل", "square.grid.2x2"), (145, "الصالة", "sofa"),
                              (156, "غرفة النوم", "bed.double"), (167, "السفرة", "fork.knife"),
                              (174, "الطاولات", "table.furniture"), (188, "الإضاءة", "lightbulb"),
                              (192, "الديكور", "leaf")]
    private struct Request: Equatable {
        let search: String
        let page: Int
        let retry: Int
        let offersOnly: Bool
        let category: Int
        let order: String
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("CityW").font(.title.bold())
                        Text("أثاث لكل غرفة").font(.subheadline)
                    }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    CityWPhoto(name: "cityw-sofa").frame(width: 150, height: 88).clipped()
                }.foregroundStyle(.white).background(CityWDesign.teal)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(categories, id: \.0) { id, title, icon in
                            Button { category = id; startSearch(query) } label: {
                                VStack(spacing: 6) {
                                    Image(systemName: icon)
                                    Text(title).font(.caption)
                                }.frame(minWidth: 68, minHeight: 54)
                                    .background(category == id ? CityWDesign.teal.opacity(0.15) : Color.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 9))
                            }.buttonStyle(.plain).accessibilityAddTraits(category == id ? .isSelected : [])
                        }
                    }
                }
                HStack {
                    Button { offersOnly.toggle(); startSearch(query) } label: {
                        Label("العروض", systemImage: offersOnly ? "tag.fill" : "tag")
                    }.buttonStyle(.bordered)
                    Menu {
                        Button("الأحدث") { order = "date"; startSearch(query) }
                        Button("السعر من الأقل") { order = "price"; startSearch(query) }
                        Button("الأكثر رواجًا") { order = "popularity"; startSearch(query) }
                    } label: { Label("ترتيب", systemImage: "arrow.up.arrow.down") }
                        .buttonStyle(.bordered)
                    Spacer()
                    Button { grid.toggle() } label: {
                        Image(systemName: grid ? "list.bullet" : "square.grid.2x2")
                    }.buttonStyle(.bordered).accessibilityLabel("تغيير عرض المنتجات")
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: grid ? 2 : 1), spacing: 10) {
                    ForEach(products) { product in productCard(product) }
                }
                if loading { ProgressView("تحميل المنتجات") }
                else if failed {
                    Text("تعذّر تحميل المنتجات.")
                    Button("إعادة المحاولة") { retry += 1 }
                } else if products.isEmpty { Text("ما لقينا منتجات مطابقة.") }
                else if more { Button("عرض المزيد") { loading = true; page += 1 } }
            }.padding(12)
        }
        .background(CityWDesign.paper)
        .navigationTitle("مجموعة CityW")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "ابحث عن أثاث")
        .onSubmit(of: .search) { startSearch(query) }
        .onChange(of: query) { _, value in if value.isEmpty { startSearch("") } }
        .toolbar { CityWCartButton() }
        .task(id: Request(search: committed, page: page, retry: retry, offersOnly: offersOnly,
                          category: category, order: order)) { await load() }
    }

    private func productCard(_ product: Product) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            NavigationLink {
                CityWLiveProductDetail(product: product)
            } label: {
                VStack(alignment: .leading, spacing: 7) {
                    AsyncImage(url: product.images.first.flatMap { URL(string: $0.thumbnail) }) { image in
                        image.resizable().scaledToFill()
                    } placeholder: { Color.secondary.opacity(0.08) }
                        .frame(height: grid ? 128 : 190)
                        .frame(maxWidth: .infinity).clipped()
                    Text(product.displayName).font(.subheadline.bold()).lineLimit(2, reservesSpace: true)
                        .padding(.horizontal, 8)
                }
            }.buttonStyle(.plain)
            if let price = product.price {
                VStack(alignment: .leading, spacing: 2) {
                    Text(price).font(.subheadline.bold())
                    if product.on_sale == true, let regular = product.regularPrice, regular != price {
                        Text(regular).strikethrough().font(.caption).foregroundStyle(.secondary)
                    }
                }.padding(.horizontal, 8)
            }
            if product.purchasable {
                CityWAddToCart(id: product.id).font(.caption).buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity).padding(.bottom, 8)
            } else {
                Text(product.is_in_stock ? "عرض التفاصيل" : "غير متوفر").font(.caption)
                    .padding([.horizontal, .bottom], 8)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: RoundedRectangle(cornerRadius: 10))
            .clipShape(RoundedRectangle(cornerRadius: 10))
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
        parts.queryItems?.append(.init(name: "orderby", value: order))
        parts.queryItems?.append(.init(name: "order", value: order == "price" ? "asc" : "desc"))
        if category != 0 { parts.queryItems?.append(.init(name: "category", value: String(category))) }
        if offersOnly { parts.queryItems?.append(.init(name: "on_sale", value: "true")) }
        do {
            var request = URLRequest(url: parts.url!)
            request.setValue("Mozilla/5.0 (iPhone) CityW/0.9", forHTTPHeaderField: "User-Agent")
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
                if let model = product.sku.flatMap(CityWProduct.preview) {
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
