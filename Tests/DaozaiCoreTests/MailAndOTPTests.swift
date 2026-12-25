import Foundation
import Testing
@testable import DaozaiCore

@Suite("Mail & OTP Tests")
struct MailAndOTPTests {

    @Test("MailAccount validates endpoints, binds custom credentialKey, and rejects Microsoft/plaintext ports")
    func mailAccountValidation() throws {
        let qq = MailAccount(email: "User@QQ.com", provider: .qq)
        let qqEp = try qq.validatedEndpoint()
        #expect(qqEp.host == "imap.qq.com")
        #expect(qqEp.port == 993)
        #expect(qq.credentialKey == "user@qq.com")
        #expect(MailProvider.netease163.needsPreLoginID)
        #expect(MailProvider.netease126.needsPreLoginID)
        #expect(!MailProvider.qq.needsPreLoginID)

        // Custom account credentialKey depends on host/port/user
        let custom1 = MailAccount(email: "a@corp.com", provider: .custom, customHost: "imap.corp.com", customPort: 993, customUsername: "alice")
        let custom2 = MailAccount(email: "a@corp.com", provider: .custom, customHost: "imap2.corp.com", customPort: 993, customUsername: "alice")
        #expect(custom1.credentialKey.hasPrefix("custom-"))
        #expect(custom1.credentialKey != custom2.credentialKey)

        // Microsoft OAuth rejections
        for acct in [
            MailAccount(email: "user@outlook.com", provider: .qq),
            MailAccount(email: "user@hotmail.com", provider: .custom, customHost: "imap.custom.com", customPort: 993),
            MailAccount(email: "user@corp.com", provider: .microsoft),
            MailAccount(email: "user@corp.com", provider: .custom, customHost: "outlook.office365.com", customPort: 993)
        ] {
            #expect(throws: MailError.microsoftUnsupported) {
                try acct.validatedEndpoint()
            }
        }

        // Port 0 and 143 plaintext rejections
        for badPort in [0, 143] {
            let acct = MailAccount(email: "a@corp.com", provider: .custom, customHost: "imap.corp.com", customPort: badPort)
            #expect(throws: MailError.insecurePortRejected) {
                try acct.validatedEndpoint()
            }
        }
    }

    @Test("IMAPProtocolCodec encodes ID, LOGIN quoting/literals, bounded ranges, and MOVE/fallback")
    func imapCommandsAndFallback() throws {
        let idCmd = String(decoding: IMAPProtocolCodec.idCommand(tag: "A0001"), as: UTF8.self)
        #expect(idCmd == "A0001 ID (\"name\" \"daozai\" \"version\" \"0.6.0\" \"vendor\" \"daozai\")\r\n")

        // Quoted-string escaping for quotes, backslashes, and spaces
        let asciiSegs = IMAPProtocolCodec.loginCommandSegments(
            tag: "A0002",
            username: "user name",
            password: #"p"a\ss word"#
        )
        #expect(asciiSegs.count == 1)
        let asciiWire = String(decoding: asciiSegs[0], as: UTF8.self)
        #expect(asciiWire == "A0002 LOGIN \"user name\" \"p\\\"a\\\\ss word\"\r\n")

        // Non-ASCII password automatically switches to {N}\r\n literal segments
        let litSegs = IMAPProtocolCodec.loginCommandSegments(
            tag: "A0003",
            username: "alice@163.com",
            password: "密码\"\\"
        )
        #expect(litSegs.count == 2)
        let firstPart = String(decoding: litSegs[0], as: UTF8.self)
        let secondPart = String(decoding: litSegs[1], as: UTF8.self)
        #expect(firstPart == "A0003 LOGIN \"alice@163.com\" {8}\r\n")
        #expect(secondPart == "密码\"\\\r\n")

        // Bounded recent window
        #expect(IMAPProtocolCodec.recentSequenceRange(exists: 0) == nil)
        #expect(IMAPProtocolCodec.recentSequenceRange(exists: 10) == "1:*")
        #expect(IMAPProtocolCodec.recentSequenceRange(exists: 30) == "1:*")
        #expect(IMAPProtocolCodec.recentSequenceRange(exists: 100) == "71:*")

        // MOVE capability vs COPY + STORE + EXPUNGE fallback
        var seq = 10
        let nextTag = { () -> String in
            seq += 1
            return "T\(seq)"
        }
        let moveCmds = IMAPProtocolCodec.moveToFolderCommands(
            nextTag: nextTag,
            uid: 42,
            destination: "Trash",
            capabilities: ["IMAP4rev1", "MOVE"]
        )
        #expect(moveCmds.count == 1)
        #expect(String(decoding: moveCmds[0], as: UTF8.self) == "T11 UID MOVE 42 \"Trash\"\r\n")

        let fallbackCmds = IMAPProtocolCodec.moveToFolderCommands(
            nextTag: nextTag,
            uid: 42,
            destination: "Trash",
            capabilities: ["IMAP4rev1", "UIDPLUS"]
        ).map { String(decoding: $0, as: UTF8.self) }
        #expect(fallbackCmds == [
            "T12 UID COPY 42 \"Trash\"\r\n",
            "T13 UID STORE 42 +FLAGS.SILENT (\\Deleted)\r\n",
            "T14 UID EXPUNGE 42\r\n"
        ])
    }

    @Test("IMAPWireBuffer parses chunked {N} literals, BODYSTRUCTURE part paths, Trash aliases, and tag mismatches")
    func imapWireFramesAndBodyStructure() throws {
        var wire = IMAPWireBuffer()
        let rawReply = """
        * OK [UIDVALIDITY 7] valid\r
        * 50 EXISTS\r
        * 50 FETCH (UID 42 FLAGS (\\Seen) BODY[HEADER] {9}\r
        Subject:\n BODY[1] {5}\r
        Hello)\r
        A002 OK fetch\r\n
        """
        let bytes = Data(rawReply.utf8)
        var frames: [IMAPResponseFrame] = []
        // Feed 7 bytes at a time to exercise cross-boundary literal buffering
        var offset = 0
        while offset < bytes.count {
            let end = min(bytes.count, offset + 7)
            frames.append(contentsOf: try wire.append(bytes[offset..<end]))
            offset = end
        }
        try wire.assertSynchronizedAtEOF()

        #expect(IMAPProtocolCodec.parseUIDValidity(from: frames) == 7)
        #expect(IMAPProtocolCodec.parseExistsCount(from: frames) == 50)
        let summaries = IMAPProtocolCodec.parseFetchSummaries(from: frames)
        #expect(summaries.count == 1)
        #expect(summaries[0].uid == 42)
        #expect(summaries[0].seen)

        let body = try #require(IMAPProtocolCodec.parseFetchBody(from: frames, targetUID: 42))
        #expect(String(decoding: try #require(body.sections["HEADER"]), as: UTF8.self) == "Subject:\n")
        #expect(String(decoding: try #require(body.sections["1"]), as: UTF8.self) == "Hello")

        // Out-of-sync tagged response detection
        #expect(IMAPProtocolCodec.parseTaggedStatus(frames.last!, expectedTag: "A003") == .tagMismatch(foundTag: "A002"))

        // Truncated literal throws on EOF
        var badWire = IMAPWireBuffer()
        _ = try badWire.append(Data("* 1 FETCH (BODY[1] {20}\r\nshort".utf8))
        #expect(throws: MailError.self) {
            try badWire.assertSynchronizedAtEOF()
        }

        // BODYSTRUCTURE selective MIME part extractor skips images & zip archives
        let structure = #"((("TEXT" "PLAIN" ("CHARSET" "UTF-8") NIL NIL "QUOTED-PRINTABLE" 100 1)("TEXT" "HTML" ("CHARSET" "UTF-8") NIL NIL "BASE64" 100 1) "ALTERNATIVE")("IMAGE" "PNG" NIL NIL NIL "BASE64" 10000000)("APPLICATION" "ZIP" NIL NIL NIL "BASE64" 33554432)("TEXT" "CALENDAR" ("CHARSET" "UTF-8") NIL NIL "BASE64" 100 1) "MIXED")"#
        let paths = IMAPProtocolCodec.parseBodyStructurePartPaths(structure)
        #expect(paths == [[1, 1], [1, 2], [4]])

        // Trash folder resolution: special-use \Trash first, then modified UTF-7 alias
        var listWire = IMAPWireBuffer()
        let listFrames = try listWire.append(Data(
            "* LIST (\\HasNoChildren) \"/\" \"INBOX\"\r\n* LIST (\\HasNoChildren) \"/\" \"&XfJSIJZk-\"\r\n* LIST (\\Trash) \"/\" \"SpecialTrash\"\r\nA004 OK list\r\n".utf8
        ))
        let entries = IMAPProtocolCodec.parseListEntries(from: listFrames)
        #expect(IMAPProtocolCodec.resolveTrashFolder(from: entries) == "SpecialTrash")

        let utf7Only = entries.filter { !$0.isTrashSpecialUse }
        #expect(IMAPProtocolCodec.resolveTrashFolder(from: utf7Only) == "&XfJSIJZk-")
        #expect(IMAPProtocolCodec.decodeModifiedUTF7("&XfJSIJZk-") == "已删除")
    }

    @Test("MIMEParser decodes RFC 2047 headers, charsets, quoted-printable, and base64")
    func mimeDecoding() {
        let subjB64 = "=?UTF-8?B?55m75b2V6aqM6K+B56CB?=" // "登录验证码"
        #expect(MIMEParser.decodeRFC2047(subjB64) == "登录验证码")

        let subjQ = "=?ISO-8859-1?Q?Hello_World=21?="
        #expect(MIMEParser.decodeRFC2047(subjQ) == "Hello World!")

        let rawMail = """
        From: "Daozai Team" <noreply@example.com>\r
        Subject: =?UTF-8?B?6aqM6K+B56CB?=\r
        Content-Type: multipart/alternative; boundary="b1"\r
        \r
        --b1\r
        Content-Type: text/plain; charset=utf-8\r
        Content-Transfer-Encoding: quoted-printable\r
        \r
        Your verification code is =38=33=34=39=32=31.\r
        --b1\r
        Content-Type: text/html; charset=utf-8\r
        Content-Transfer-Encoding: base64\r
        \r
        PHA+6aqM6K+B56CBOjgzNDkyMTwvcD4=\r
        --b1--\r
        """
        let parsed = MIMEParser.parseMessage(raw: Data(rawMail.utf8))
        #expect(parsed.from == "Daozai Team")
        #expect(parsed.subject == "验证码")
        #expect(parsed.plainBody.contains("834921"))
        #expect(parsed.htmlBody.contains("<p>验证码:834921</p>"))
    }

    @Test("MailBodyFormatter structures HTML, strips hidden preheaders, and extracts links")
    func mailBodyFormatting() {
        let html = """
        <html><head><style>p{color:red}</style></head><body>
          <div style="display:none;max-height:0"><span>隐藏预填</span><p>假验证码 123456</p></div>
          <!--[if mso]><table><tr><td>Outlook Only</td></tr></table><![endif]-->
          <h1>订单确认</h1>
          <p>您好，<strong>订单已支付</strong>：<a href="https://example.com/doc?a=1&amp;b=2">查看详情</a></p>
          <ol><li>先备份</li><li>再升级</li></ol>
          <blockquote>注意：周五前提交</blockquote><hr>
          <img src="logo.png" alt="logo"><img src="receipt.png" alt="电子发票">
        </body></html>
        """
        let lines = MailBodyFormatter.lines(html: html, plain: "订单确认")
        #expect(lines.first?.kind == .title)
        #expect(lines.first?.text == "订单确认")
        #expect(!lines.contains(where: { $0.text.contains("123456") || $0.text.contains("Outlook Only") || $0.text.contains("color:red") }))
        #expect(lines.contains(where: { $0.kind == .numbered && $0.text == "1. 先备份" }))
        #expect(lines.contains(where: { $0.kind == .quote && $0.text == "注意：周五前提交" }))
        #expect(lines.contains(where: { $0.kind == .divider }))
        #expect(lines.contains(where: { $0.text.contains("[图片：电子发票]") }))
        #expect(!lines.contains(where: { $0.text.lowercased().contains("logo") }))

        let links = MailBodyFormatter.extractLinks(html: html, plain: "")
        #expect(links.count == 1)
        #expect(links[0].url == "https://example.com/doc?a=1&b=2")
        #expect(links[0].label == "查看详情")
    }

    @Test("MailOTPExtractor extracts multilingual codes and rejects false positives")
    func otpExtractorPositiveAndNegative() {
        // Positive cases
        #expect(MailOTPExtractor.extract(subject: "【某某】验证码", body: "您的验证码是：834921，10分钟内有效。")?.code == "834921")
        #expect(MailOTPExtractor.extract(subject: "", body: "您的验证码是：８３４９２１，10分钟内有效")?.code == "834921")
        #expect(MailOTPExtractor.extract(subject: "Your verification code", body: "Your verification code is 552310. It expires in 10 minutes.")?.code == "552310")
        #expect(MailOTPExtractor.extract(subject: "验证码 K7Q2-9XMP", body: "10 分钟内有效")?.code == "K7Q2-9XMP")
        #expect(MailOTPExtractor.extract(subject: "", body: "認証コード：628491")?.code == "628491")
        #expect(MailOTPExtractor.extract(subject: "", body: "인증번호는 491827 입니다.")?.code == "491827")
        #expect(MailOTPExtractor.extract(subject: "", body: "Your verification code: QXTRPA")?.code == "QXTRPA")
        #expect(MailOTPExtractor.extract(subject: "", body: "验证码：834921，如非本人操作请忽略。订单号 987654")?.code == "834921")

        // Emphasized HTML without nearby strong keyword
        let emphHTML = "<p>尊敬的用户，您正在进行登录操作。</p><p>本次校验：<b>834921</b></p>"
        let emphText = MailBodyFormatter.htmlToText(emphHTML)
        let emphList = MailBodyFormatter.emphasizedSegments(in: emphHTML)
        #expect(MailOTPExtractor.extract(subject: "", body: emphText, emphasized: emphList)?.code == "834921")

        // Negative cases (orders, currency, times, years, phones, meetings, prose)
        let negatives: [(String, String)] = [
            ("", "您的订单号 12345678 已发货"),
            ("", "订单 482913，金额 ￥1,299.00"),
            ("", "会议号 123 456 789"),
            ("", "2026年10月30日 13:20 开始"),
            ("", "客服电话 400-800-8888"),
            ("", "优惠券码 SAVE20，立减 20 元"),
            ("", "https://example.com/verify/482913"),
            ("", "卡尾号 8891"),
            ("", "邮编 200120"),
            ("", "Your verification code is SECURE."),
            ("", "Verification code: Action Required"),
            ("", "Please verify your email and click CONTINUE."),
            ("", "CODE: GITHUB"),
            ("", "Verification code: https://example.com/QXTRPA")
        ]
        for (subj, body) in negatives {
            #expect(MailOTPExtractor.extract(subject: subj, body: body) == nil)
        }
    }
}
