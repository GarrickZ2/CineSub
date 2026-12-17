import Foundation

/// 开场前：根据 TMDB 资料 + 用户补充的简介，让大模型整理出「影片背景卡」。
enum BriefGenerator {
    static func generate(detail: TMDBMovieDetail?, title: String, userNotes: String, target: TargetLanguage,
                         client: OpenRouterClient, model: String) async throws -> FilmBrief {
        var info = "片名：\(title)\n"
        if let d = detail {
            if let o = d.movie.originalTitle { info += "原名：\(o)\n" }
            if let y = d.movie.year { info += "年份：\(y)\n" }
            if let l = d.movie.originalLanguage { info += "原始语言：\(l)\n" }
            if !d.genres.isEmpty { info += "类型：\(d.genres.joined(separator: "、"))\n" }
            if let o = d.movie.overview, !o.isEmpty { info += "中文简介：\(o)\n" }
            if let o = d.englishOverview, !o.isEmpty { info += "English overview: \(o)\n" }
            if !d.cast.isEmpty {
                info += "角色表（演员 — 角色）：\n"
                for c in d.cast { info += "- \(c.name) — \(c.character ?? "")\n" }
            }
        }
        if !userNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            info += "用户补充的资料：\n\(userNotes)\n"
        }

        let system = """
        你是资深影视字幕组的统筹，在开播前为译者准备一份「影片背景卡」，帮助实时字幕翻译保持人名统一、理解剧情与人物关系。
        结合下面的资料和你对这部作品的了解（不确定的内容不要编造）输出 JSON：
        {
          "synopsis": "剧情背景与世界观，300字以内，不剧透结局",
          "tone": "语言风格与翻译建议，例如：黑帮片，台词粗俗简短；角色之间的称呼习惯等，100字以内",
          "characters": [{"name": "台词中会出现的原文名字", "zh": "该角色在\(target.promptName)中的通行译名", "description": "身份与人物关系，30字以内"}],
          "glossary": [{"source": "专有名词/地名/组织/口头禅原文", "target": "\(target.promptName)译法"}]
        }
        synopsis、tone、description 用简体中文写；zh 和 target 用\(target.promptName)。characters 用角色名（不是演员名），最多 20 个；glossary 最多 30 条。只输出 JSON。
        """
        let text = try await client.complete(
            model: model,
            messages: [.init(role: "system", content: system), .init(role: "user", content: info)],
            temperature: 0.2, maxTokens: 2500)
        do {
            return try JSONDecoder().decode(FilmBrief.self, from: OpenRouterClient.extractJSON(text))
        } catch {
            throw APIError.badResponse(L("背景卡解析失败，请重试"))
        }
    }
}
