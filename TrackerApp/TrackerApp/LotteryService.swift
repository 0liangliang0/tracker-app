import Foundation

enum LotteryError: LocalizedError {
    case badResponse
    case parseFailed

    var errorDescription: String? {
        switch self {
        case .badResponse: return "网络响应异常"
        case .parseFailed: return "开奖数据解析失败"
        }
    }
}

/// 彩票开奖数据服务：福彩官网 + 体彩官网
final class LotteryService {
    static let shared = LotteryService()

    private func fetchData(_ url: URL, referer: String) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15", forHTTPHeaderField: "User-Agent")
        request.setValue(referer, forHTTPHeaderField: "Referer")
        request.setValue("application/json, text/plain, */*", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 20

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw LotteryError.badResponse
        }
        return data
    }

    func fetchLatest(type: LotteryType, count: Int = 5) async throws -> [LotteryDraw] {
        if type.provider == "cwl" {
            let url = URL(string: "https://www.cwl.gov.cn/cwl_admin/front/cwlkj/search/kjxx/findDrawNotice?name=\(type.apiParam)&issueCount=\(count)")!
            let data = try await fetchData(url, referer: "https://www.cwl.gov.cn/")
            return try parseCWL(data, type: type)
        } else {
            let url = URL(string: "https://webapi.sporttery.cn/gateway/lottery/getHistoryPageListV1.qry?gameNo=\(type.apiParam)&provinceId=0&pageSize=\(count)&isVerify=1&pageNo=1")!
            let data = try await fetchData(url, referer: "https://www.sporttery.cn/")
            return try parseSporttery(data, type: type)
        }
    }

    private func parseCWL(_ data: Data, type: LotteryType) throws -> [LotteryDraw] {
        struct Item: Codable {
            let code: String
            let red: String
            let blue: String
            let date: String
            let poolmoney: String?
        }
        struct Response: Codable {
            let state: Int
            let result: [Item]?
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard response.state == 0, let result = response.result else { throw LotteryError.parseFailed }
        return result.map { item in
            let numbers = item.red.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
            let special = item.blue.isEmpty ? [] : item.blue.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
            return LotteryDraw(issue: item.code, type: type, numbers: numbers, special: special,
                               date: item.date, pool: item.poolmoney)
        }
    }

    private func parseSporttery(_ data: Data, type: LotteryType) throws -> [LotteryDraw] {
        struct Item: Codable {
            let lotteryDrawNum: String
            let lotteryDrawResult: String
            let lotteryDrawTime: String
            let poolBalanceAfterdraw: String?
        }
        struct Value: Codable { let list: [Item]? }
        struct Response: Codable {
            let success: Bool
            let value: Value?
        }
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard response.success, let list = response.value?.list else { throw LotteryError.parseFailed }
        return list.map { item in
            let balls = item.lotteryDrawResult.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)
            let main = Array(balls.prefix(type.mainBallCount))
            let special = type.specialBallCount > 0
                ? Array(balls.dropFirst(type.mainBallCount).prefix(type.specialBallCount))
                : []
            return LotteryDraw(issue: item.lotteryDrawNum, type: type, numbers: main, special: special,
                               date: item.lotteryDrawTime, pool: item.poolBalanceAfterdraw)
        }
    }
}
