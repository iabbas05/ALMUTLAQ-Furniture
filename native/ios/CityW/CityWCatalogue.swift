import SwiftUI

struct CityWCatalogue: View {
    let home: Bool
    let favorites: Set<String>
    let toggle: (String) -> Void
    let openPlanner: () -> Void
    @State private var query = ""
    @State private var category = "الكل"
    @State private var alphabetical = false
    @State private var showFilters = false

    private var products: [CityWProduct] {
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = CityWProduct.all.filter {
            (category == "الكل" || category == $0.category) &&
            (search.isEmpty || $0.name.localizedStandardContains(search) || $0.id.contains(search))
        }
        return alphabetical ? matches.sorted { $0.name.localizedCompare($1.name) == .orderedAscending } : matches
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("CityW").font(.system(size: 31, weight: .black)).foregroundStyle(CityWDesign.teal)
                    Spacer()
                    CityWStoreButton(title: "السلة", icon: "cart", url: CityWStore.cart)
                        .frame(minHeight: 44)
                }
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("ابحث عن أثاث، غرف، أو منتجات", text: $query)
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .accessibilityLabel("مسح البحث")
                    }
                }.padding(12).background(.black.opacity(0.045), in: RoundedRectangle(cornerRadius: 12))
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("CityW").font(.title.bold())
                        Text(home ? "صمّم غرفتك بأسلوبك" : "أثاث عصري لكل غرف المنزل").font(.headline)
                        if home {
                            Button("ابدأ تخطيط الغرفة", action: openPlanner)
                                .buttonStyle(.bordered)
                                .tint(.white)
                        }
                    }.padding(14).frame(maxWidth: .infinity, alignment: .leading)
                    CityWPhoto(name: home ? "cityw-room" : "cityw-sofa")
                        .frame(width: 148, height: 130).clipped().accessibilityHidden(true)
                }
                .foregroundStyle(.white).background(CityWDesign.teal)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                Text(home ? "تسوّق حسب القسم" : "مجموعة CityW").font(.title2.bold())
                CityWStoreButton(title: "تسوّق كل منتجات CityW", icon: "bag", url: CityWStore.shop)
                    .buttonStyle(.borderedProminent)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        categoryButton("الكل", icon: "square.grid.2x2")
                        categoryButton("غرف المعيشة", icon: "sofa")
                        categoryButton("الطاولات", icon: "table.furniture")
                    }
                }
                HStack {
                    Button { showFilters = true } label: { Label("تصفية", systemImage: "line.3.horizontal.decrease") }
                        .buttonStyle(.borderedProminent)
                    Spacer()
                    Text("\(products.count) منتجات").foregroundStyle(.secondary)
                }
                if products.isEmpty {
                    ContentUnavailableView.search(text: query)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 12) {
                    ForEach(products) { product in
                        VStack(alignment: .leading, spacing: 8) {
                            NavigationLink {
                                CityWProductPage(product: product, favorite: favorites.contains(product.id),
                                                 toggle: { toggle(product.id) })
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    CityWPhoto(name: product.photo)
                                        .frame(height: 125).frame(maxWidth: .infinity)
                                        .clipped().accessibilityHidden(true)
                                    Text(product.name).font(.subheadline.bold())
                                        .lineLimit(2).padding(.horizontal, 8)
                                    Text(product.official ? "CityW" : "قطعة تجريبية")
                                        .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
                                }.frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(.plain)
                            if let url = CityWStore.add(product) {
                                CityWStoreButton(title: "أضف إلى السلة", icon: "cart.badge.plus", url: url)
                                    .font(.subheadline.bold()).buttonStyle(.borderedProminent)
                                    .padding([.horizontal, .bottom], 8)
                            } else {
                                Button("خطّط غرفتك", action: openPlanner).buttonStyle(.bordered)
                                    .padding([.horizontal, .bottom], 8)
                            }
                        }
                        .background(.white, in: RoundedRectangle(cornerRadius: 12))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(alignment: .topLeading) {
                            Button { toggle(product.id) } label: {
                                Image(systemName: favorites.contains(product.id) ? "heart.fill" : "heart")
                                    .frame(width: 44, height: 44).background(.white.opacity(0.95), in: Circle())
                            }.accessibilityLabel("المفضلة").padding(5)
                        }
                    }
                }
            }.padding(16)
        }
        .background(CityWDesign.paper)
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("ترتيب المنتجات", isPresented: $showFilters, titleVisibility: .visible) {
            Button("حسب الاسم") { alphabetical = true }
            Button("ترتيب الكتالوج") { alphabetical = false }
        }
    }

    private func categoryButton(_ title: String, icon: String) -> some View {
        Button { category = title } label: {
            VStack(spacing: 7) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.caption.bold())
            }.padding(.horizontal, 12).frame(minWidth: 80, minHeight: 64)
                .background(category == title ? CityWDesign.teal.opacity(0.15) : .white,
                            in: RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain)
    }
}

struct CityWProductPage: View {
    let product: CityWProduct
    let favorite: Bool
    let toggle: () -> Void
    @State private var showAR = false
    @State private var quantity = 1

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CityWPhoto(name: product.photo).frame(height: 300).frame(maxWidth: .infinity)
                    .clipped().clipShape(RoundedRectangle(cornerRadius: 14))
                HStack {
                    Text(product.name).font(.title2.bold())
                    Spacer()
                    Button(action: toggle) { Image(systemName: favorite ? "heart.fill" : "heart") }
                        .frame(width: 44, height: 44).accessibilityLabel("المفضلة")
                }
                Text("مقاسات الديمو · عرض × عمق × ارتفاع")
                    .font(.subheadline).foregroundStyle(.secondary)
                Text("\(product.width.formatted()) × \(product.depth.formatted()) × \(product.height.formatted()) م")
                    .font(.headline).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white, in: RoundedRectangle(cornerRadius: 10))
                if product.official {
                    Stepper("الكمية: \(quantity)", value: $quantity, in: 1...99)
                    CityWStoreButton(title: "السعر والتوفر والتوصيل", icon: "tag",
                                     url: CityWStore.root.appendingPathComponent("product/3-seater-fabric-sofa-warm-beige-square-arm/"))
                }
            }.padding(16)
        }
        .navigationTitle("تفاصيل المنتج")
        .navigationBarTitleDisplayMode(.inline)
        .background(CityWDesign.paper)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                if let cart = CityWStore.add(product, quantity: quantity),
                   let checkout = CityWStore.add(product, quantity: quantity, checkout: true) {
                    HStack {
                        CityWStoreButton(title: "أضف إلى السلة", icon: "cart.badge.plus", url: cart)
                        CityWStoreButton(title: "اشتر الآن", icon: "bag", url: checkout)
                    }.buttonStyle(.borderedProminent)
                }
                Button { showAR = true } label: {
                    Label("جرّب في غرفتك", systemImage: "arkit").frame(maxWidth: .infinity, minHeight: 36)
                }.buttonStyle(.bordered)
            }.padding().background(.regularMaterial)
        }
        .fullScreenCover(isPresented: $showAR) { CityWARScreen(product: product) }
    }
}
