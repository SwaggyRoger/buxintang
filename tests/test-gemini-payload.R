setwd("D:/claude-projects/fortune_teller")
suppressMessages({ library(shiny); library(bslib); library(httr2) })
for (f in list.files("R", full.names = TRUE)) source(f, encoding = "UTF-8")

Sys.setenv(GEMINI_API_KEY = "DUMMY-KEY-FOR-SHAPE-CHECK")

dv    <- build_divination(c(9L, 8L, 7L, 6L, 8L, 7L))
brief <- format_hexagram_brief(dv, "要不要辭掉現在的工作？", cast_stamp(), 1L)

req <- .build_request(brief)

cat("== URL ==\n"); print(req$url)
cat("\n== Method ==\n"); print(req$method)
cat("\n== Headers ==\n")
h <- req$headers
for (nm in names(h)) {
  v <- as.character(h[[nm]])
  if (nm == "x-goog-api-key") v <- paste0(substr(v, 1, 6), "…(遮蔽)")
  cat(sprintf("  %-18s %s\n", nm, v))
}

cat("\n== Body (JSON) ==\n")
body <- req$body$data
# system prompt / user message 太長，只印骨架
shape <- body
shape$systemInstruction$parts[[1]]$text <-
  paste0("<", nchar(body$systemInstruction$parts[[1]]$text), " 字元的系統提示>")
shape$contents[[1]]$parts[[1]]$text <-
  paste0("<", nchar(body$contents[[1]]$parts[[1]]$text), " 字元的卦單>")
cat(jsonlite::toJSON(shape, auto_unbox = TRUE, pretty = TRUE), "\n")

cat("\n== 檢查 ==\n")
chk <- function(cond, msg) cat(if (isTRUE(cond)) "  ok   " else "  FAIL ", msg, "\n")
chk(grepl("/models/gemini-4-hydrogen:generateContent$", req$url), "endpoint = gemini-4-hydrogen:generateContent")
chk(!grepl("key=", req$url),                                   "金鑰不放在 URL query string")
chk(nzchar(as.character(h[["x-goog-api-key"]])),               "金鑰走 x-goog-api-key 標頭")
chk(identical(body$generationConfig$thinkingConfig$thinkingLevel, "MEDIUM"), "thinkingLevel = MEDIUM")
chk(body$generationConfig$maxOutputTokens >= 4000,             "maxOutputTokens 足夠容納思考 + 回覆")
chk(identical(body$contents[[1]]$role, "user") && length(body$contents) == 1L,
                                                               "只有一則 user 訊息")
chk(nzchar(body$systemInstruction$parts[[1]]$text),            "系統提示放在 systemInstruction")

cat("\n== 回應解析（模擬 thought part 在前） ==\n")
fake <- list(
  candidates = list(list(
    finishReason = "STOP",
    content = list(role = "model", parts = list(
      list(text = "（思考摘要）", thought = TRUE),
      list(text = "【籤解】\n第一段。"),
      list(text = "\n【啟】\n收。")
    ))
  )),
  usageMetadata = list(promptTokenCount = 100, candidatesTokenCount = 50)
)
txt <- .extract_text(fake)
chk(grepl("【籤解】", txt) && grepl("【啟】", txt) && !grepl("思考摘要", txt),
    "略過 thought part，取出所有回覆文字")
cat("  取出：", gsub("\n", " / ", txt), "\n")
chk(identical(.extract_text(list(candidates = list(list(finishReason = "SAFETY")))), ""),
    "被擋下、沒有 content 時不會報錯")
