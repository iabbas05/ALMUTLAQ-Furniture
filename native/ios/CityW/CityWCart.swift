import SwiftUI
import Security

@MainActor
final class CityWCart: ObservableObject {
    struct Snapshot: Decodable {
        struct Item: Decodable, Identifiable {
            let key: String
            let name: String
            let quantity: Int
            let images: [CityWLiveShop.Product.Picture]
            let totals: ItemTotals
            var id: String { key }
        }
        struct ItemTotals: Decodable { let line_total: String }
        struct Totals: Decodable {
            let total_price: String
            let total_discount: String
            let currency_code: String
            let currency_minor_unit: Int

            func format(_ amount: String) -> String {
                guard let value = Double(amount) else { return amount }
                return (value / pow(10, Double(currency_minor_unit))).formatted(.currency(code: currency_code))
            }
        }
        struct Coupon: Decodable, Identifiable {
            let code: String
            var id: String { code }
        }

        let items: [Item]
        let totals: Totals
        let coupons: [Coupon]
    }

    @Published private(set) var snapshot: Snapshot?
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    private let key: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                     kSecAttrService as String: "sa.cityw.app.preview.cart",
                                     kSecAttrAccount as String: "woo-store"]
    private var token: String?
    private let session = URLSession(configuration: .ephemeral)

    init() {
        var query = key
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
           let data = result as? Data { token = String(data: data, encoding: .utf8) }
    }

    private func storeToken(_ value: String) {
        guard token != value else { return }
        token = value
        let data = Data(value.utf8)
        if SecItemUpdate(key as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
            var item = key
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(item as CFDictionary, nil)
        }
    }

    private func send(_ path: String, body: [String: Any]? = nil) async throws -> Snapshot {
        var request = URLRequest(url: CityWStore.root.appendingPathComponent("wp-json/wc/store/v1/" + path))
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 25
        request.setValue("Mozilla/5.0 (iPhone) CityW/0.8", forHTTPHeaderField: "User-Agent")
        request.setValue(token, forHTTPHeaderField: "Cart-Token")
        if let body {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            if let problem = try? JSONDecoder().decode(StoreProblem.self, from: data) {
                throw problem
            }
            throw URLError(.badServerResponse)
        }
        if let token = http.value(forHTTPHeaderField: "Cart-Token") { storeToken(token) }
        return try JSONDecoder().decode(Snapshot.self, from: data)
    }

    private struct StoreProblem: LocalizedError, Decodable {
        let message: String
        var errorDescription: String? { message }
    }

    @discardableResult
    func perform(_ action: String? = nil, body: [String: Any]? = nil) async -> Bool {
        guard !busy else { return false }
        busy = true
        message = nil
        defer { busy = false }
        do {
            if token == nil && action != nil { snapshot = try await send("cart") }
            snapshot = try await send(action.map { "cart/" + $0 } ?? "cart", body: body)
            return true
        } catch {
            message = (error as? StoreProblem)?.message ?? "تعذّر تحديث السلة. افتح السلة وتأكد من الكمية قبل المحاولة مرة ثانية."
            if action != nil { snapshot = (try? await send("cart")) ?? snapshot }
            return false
        }
    }
}

struct CityWAddToCart: View {
    @EnvironmentObject private var cart: CityWCart
    let id: Int
    var quantity = 1
    var title = "أضف إلى السلة"
    @State private var showCart = false
    @State private var showError = false

    var body: some View {
        Button {
            Task {
                if await cart.perform("add-item", body: ["id": id, "quantity": quantity]) {
                    showCart = true
                } else { showError = true }
            }
        } label: { Label(title, systemImage: "cart.badge.plus") }
        .disabled(cart.busy)
        .sheet(isPresented: $showCart) { NavigationStack { CityWCartScreen() } }
        .alert("تعذّرت الإضافة", isPresented: $showError) {
            Button("تم", role: .cancel) {}
        } message: { Text(cart.message ?? "حاول مرة ثانية.") }
    }
}

struct CityWCartScreen: View {
    @EnvironmentObject private var cart: CityWCart
    @Environment(\.dismiss) private var dismiss
    @State private var coupon = ""

    var body: some View {
        List {
            if cart.busy { ProgressView() }
            if let message = cart.message {
                Text(message).foregroundStyle(.red)
            }
            if let value = cart.snapshot {
                if value.items.isEmpty {
                    ContentUnavailableView("سلتك فاضية", systemImage: "cart")
                } else {
                    Section("منتجاتك") {
                        ForEach(value.items) { item in
                            HStack {
                                AsyncImage(url: item.images.first.flatMap { URL(string: $0.thumbnail) }) { image in
                                    image.resizable().scaledToFit()
                                } placeholder: { Color.secondary.opacity(0.08) }
                                    .frame(width: 64, height: 64)
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(item.name).font(.subheadline.bold())
                                    Text(value.totals.format(item.totals.line_total))
                                    HStack {
                                        Button { change(item, by: -1) } label: { Image(systemName: "minus.circle") }
                                            .accessibilityLabel("تقليل الكمية")
                                        Text(item.quantity.formatted()).monospacedDigit()
                                        Button { change(item, by: 1) } label: { Image(systemName: "plus.circle") }
                                            .accessibilityLabel("زيادة الكمية")
                                        Spacer()
                                        Button(role: .destructive) { remove(item) } label: { Image(systemName: "trash") }
                                            .accessibilityLabel("حذف")
                                    }.buttonStyle(.borderless).disabled(cart.busy)
                                }
                            }
                        }
                    }
                    Section("كود الخصم") {
                        TextField("أدخل الكود", text: $coupon).textInputAutocapitalization(.characters)
                        Button("تطبيق الخصم") {
                            let code = coupon.trimmingCharacters(in: .whitespacesAndNewlines)
                            Task { if await cart.perform("apply-coupon", body: ["code": code]) { coupon = "" } }
                        }.disabled(coupon.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || cart.busy)
                        ForEach(value.coupons) { item in
                            HStack {
                                Text(item.code)
                                Spacer()
                                Button("إزالة", role: .destructive) {
                                    Task { await cart.perform("remove-coupon", body: ["code": item.code]) }
                                }.buttonStyle(.borderless).disabled(cart.busy)
                            }
                        }
                    }
                    Section("الإجمالي") {
                        LabeledContent("الخصم", value: value.totals.format(value.totals.total_discount))
                        LabeledContent("المبلغ الحالي", value: value.totals.format(value.totals.total_price))
                        NavigationLink("مراجعة الطلب") { CityWOrderReview() }
                    }
                }
            } else if !cart.busy {
                Button("إعادة المحاولة") { Task { await cart.perform() } }
            }
        }.navigationTitle("السلة")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("تم") { dismiss() } } }
            .refreshable { await cart.perform() }
            .task { if cart.snapshot == nil { await cart.perform() } }
    }

    private func remove(_ item: CityWCart.Snapshot.Item) {
        Task { await cart.perform("remove-item", body: ["key": item.key]) }
    }

    private func change(_ item: CityWCart.Snapshot.Item, by delta: Int) {
        let quantity = item.quantity + delta
        if quantity == 0 { remove(item); return }
        Task { await cart.perform("update-item", body: ["key": item.key, "quantity": quantity]) }
    }
}

private struct CityWOrderReview: View {
    @EnvironmentObject private var cart: CityWCart
    var body: some View {
        List {
            if let snapshot = cart.snapshot {
                ForEach(snapshot.items) { item in
                    LabeledContent(item.name, value: item.quantity.formatted())
                }
                LabeledContent("المبلغ الحالي", value: snapshot.totals.format(snapshot.totals.total_price))
            }
            Label("الدفع وإنشاء الطلب بانتظار ربط بوابة المتجر.", systemImage: "creditcard")
                .foregroundStyle(.secondary)
        }.navigationTitle("مراجعة الطلب")
    }
}
