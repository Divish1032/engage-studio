import Foundation

public enum PageScripts {
    public static func extractionScript(for platform: Platform) -> String {
        let selectorsDict: [String: String] = [
            "authorSelector": platform.customSelectors.authorSelector,
            "bodySelector": platform.customSelectors.bodySelector,
            "commentSelector": platform.customSelectors.commentSelector,
            "replyInputSelector": platform.customSelectors.replyInputSelector,
            "titleSelector": platform.customSelectors.titleSelector
        ]
        let selectorsJSON = encodeJSON(selectorsDict)
        let customJSJSON = encodeJSON(platform.customExtractorJS)
        let kindJSON = encodeJSON(platform.extractorKind.rawValue)

        return """
        (() => {
          const kind = \(kindJSON);
          const selectors = \(selectorsJSON);
          const customJS = \(customJSJSON);

          const clean = (s) => (s || '').replace(/\\u00A0/g, ' ').replace(/\\n{3,}/g, '\\n\\n').trim();
          const textOf = (el) => {
            if (!el) return '';
            if (el.tagName === 'META') return clean(el.getAttribute('content'));
            return clean(el.innerText || el.textContent);
          };
          const firstText = (sel, root = document) => {
            if (!sel) return '';
            try {
              const el = root.querySelector(sel);
              return textOf(el);
            } catch (_) { return ''; }
          };
          const allTexts = (sel, limit = 6, root = document) => {
            if (!sel) return [];
            try {
              return Array.from(root.querySelectorAll(sel))
                .map(el => textOf(el))
                .filter(t => t.length > 12)
                .slice(0, limit);
            } catch (_) { return []; }
          };

          const selectedText = clean(window.getSelection ? String(window.getSelection()) : '');
          let result = {
            url: location.href,
            pageTitle: document.title || '',
            title: '',
            body: '',
            author: '',
            community: '',
            selectedText,
            comments: [],
            isCommentView: false
          };

          if (customJS && customJS.trim().length > 0) {
            try {
              const fn = new Function('selectors', 'selectedText', customJS);
              const out = fn(selectors, selectedText);
              if (out && typeof out === 'object') {
                return JSON.stringify(Object.assign(result, out));
              } else if (typeof out === 'string') {
                result.body = clean(out);
                return JSON.stringify(result);
              }
            } catch (e) {
              // Fall through to built-in extractor if custom JS throws
            }
          }

          if (kind === 'reddit') {
            const m = location.pathname.match(/\\/r\\/([^\\/]+)/i);
            if (m) result.community = 'r/' + m[1];
            result.isCommentView = location.pathname.includes('/comment/');

            const post = document.querySelector('shreddit-post');
            if (post) {
              result.title = clean(post.getAttribute('post-title')) || firstText('h1, [slot="title"]', post);
              result.author = clean(post.getAttribute('author')) || firstText('[slot="authorName"]', post);
              result.body = firstText('[slot="text-body"], [id$="-post-rtjson-content"]', post);
              if (!result.community) {
                const sub = clean(post.getAttribute('subreddit-prefixed-name'));
                if (sub) result.community = sub;
              }
            }

            if (!result.title) {
              result.title = firstText('.thing.link a.title, h1, meta[property="og:title"]');
            }
            if (!result.body) {
              result.body = firstText('.expando .usertext-body, [data-test-id="post-content"], [slot="text-body"]');
            }
            if (!result.author) {
              result.author = firstText('.thing.link a.author, a[href*="/user/"]');
            }

            const shComments = Array.from(document.querySelectorAll('shreddit-comment'));
            if (shComments.length > 0) {
              result.comments = shComments.slice(0, 8).map(c => {
                const who = clean(c.getAttribute('author'));
                const txt = firstText('[slot="comment"], div[id$="-comment-rtjson-content"]', c);
                return txt ? (who ? (who + ': ' + txt) : txt) : '';
              }).filter(Boolean);
            } else {
              result.comments = allTexts('.comment .usertext-body .md', 8);
            }
          } else if (kind === 'hackerNews') {
            result.community = 'Hacker News';
            result.title = firstText('.fatitem .titleline > a, .titleline > a');
            result.author = firstText('.fatitem .hnuser');
            result.body = firstText('.fatitem .toptext');
            result.comments = Array.from(document.querySelectorAll('.comtr')).slice(0, 8).map(row => {
              const who = firstText('.hnuser', row);
              const txt = firstText('.commtext', row);
              return txt ? (who ? (who + ': ' + txt) : txt) : '';
            }).filter(Boolean);
            result.isCommentView = location.search.includes('id=');
          } else if (kind === 'xTwitter') {
            result.community = 'X / Twitter';
            const tweets = Array.from(document.querySelectorAll('article[data-testid="tweet"]'));
            if (tweets.length > 0) {
              const primary = tweets[0];
              result.author = firstText('[data-testid="User-Name"]', primary).replace(/\\n+/g, ' ');
              result.body = firstText('[data-testid="tweetText"]', primary);
              result.title = result.body.slice(0, 90);
              result.comments = tweets.slice(1, 7).map(t => {
                const who = firstText('[data-testid="User-Name"]', t).replace(/\\n+/g, ' ');
                const txt = firstText('[data-testid="tweetText"]', t);
                return txt ? (who ? (who + ': ' + txt) : txt) : '';
              }).filter(Boolean);
            }
            result.isCommentView = location.pathname.includes('/status/');
          } else if (kind === 'linkedIn') {
            result.community = 'LinkedIn';
            const post = document.querySelector('.feed-shared-update-v2, .update-components-text, main article');
            if (post) {
              result.author = firstText('.update-components-actor__name, .feed-shared-actor__name', post);
              result.body = firstText('.update-components-text, .feed-shared-update-v2__description', post) || textOf(post);
              result.title = result.body.slice(0, 90);
            }
            result.comments = allTexts('.comments-comment-item__main-content, .comments-comment-entity__content', 6);
          } else if (kind === 'github') {
            const parts = location.pathname.split('/').filter(Boolean);
            if (parts.length >= 2) result.community = parts[0] + '/' + parts[1];
            result.title = firstText('.js-issue-title, bdi.js-issue-title, h1');
            result.author = firstText('.author, .timeline-comment-header .author');
            const bodies = allTexts('.comment-body, .markdown-body', 8);
            if (bodies.length > 0) {
              result.body = bodies[0];
              result.comments = bodies.slice(1);
            }
            result.isCommentView = /\\/(issues|pull|discussions)\\/\\d+/.test(location.pathname);
          } else {
            result.title = firstText(selectors.titleSelector) || document.title;
            result.author = firstText(selectors.authorSelector);
            result.body = firstText(selectors.bodySelector) || clean(document.body ? document.body.innerText : '').slice(0, 5000);
            result.comments = allTexts(selectors.commentSelector, 6);
            result.community = location.hostname.replace(/^www\\./, '');
          }

          if (!result.body && kind !== 'genericWeb') {
            result.body = firstText(selectors.bodySelector) || clean(document.body ? document.body.innerText : '').slice(0, 3500);
          }
          if (!result.title) {
            result.title = firstText('meta[property="og:title"]') || document.title || '';
          }
          if (!result.community) {
            result.community = location.hostname.replace(/^www\\./, '');
          }

          result.body = (result.body || '').slice(0, 6000);
          result.comments = (result.comments || []).map(c => c.slice(0, 900));
          return JSON.stringify(result);
        })();
        """
    }

    public static func insertTextScript(text: String, platform: Platform) -> String {
        let textJSON = encodeJSON(text)
        var candidates: [String] = []
        let custom = platform.customSelectors.replyInputSelector.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty {
            candidates.append(custom)
        }
        switch platform.extractorKind {
        case .reddit:
            candidates.append(contentsOf: [
                "shreddit-composer [contenteditable='true']",
                "div[name='body'][contenteditable='true']",
                "textarea[name='text']",
                "div[contenteditable='true'][role='textbox']",
                "textarea"
            ])
        case .hackerNews:
            candidates.append(contentsOf: ["textarea[name='text']", "textarea"])
        case .xTwitter:
            candidates.append(contentsOf: ["[data-testid='tweetTextarea_0']", "div[contenteditable='true'][role='textbox']"])
        case .linkedIn:
            candidates.append(contentsOf: [".ql-editor[contenteditable='true']", "div[contenteditable='true'][role='textbox']"])
        case .github:
            candidates.append(contentsOf: ["textarea[name='comment[body]']", "textarea#new_comment_field", "textarea"])
        case .genericWeb:
            candidates.append(contentsOf: ["textarea", "[contenteditable='true'][role='textbox']", "[contenteditable='true']"])
        }
        let candidatesJSON = encodeJSON(candidates)

        return """
        (() => {
          const text = \(textJSON);
          const selectors = \(candidatesJSON);

          const isVisible = (el) => {
            if (!el) return false;
            const rect = el.getBoundingClientRect();
            const style = window.getComputedStyle(el);
            return rect.width > 10 && rect.height > 10 && style.visibility !== 'hidden' && style.display !== 'none';
          };

          const findTarget = () => {
            const active = document.activeElement;
            if (active && (active.tagName === 'TEXTAREA' || (active.tagName === 'INPUT' && active.type === 'text') || active.isContentEditable)) {
              return { el: active, selector: 'activeElement' };
            }
            for (const sel of selectors) {
              try {
                const matches = Array.from(document.querySelectorAll(sel));
                const hit = matches.find(isVisible);
                if (hit) return { el: hit, selector: sel };
              } catch (_) {}
            }
            return null;
          };

          const target = findTarget();
          if (!target) {
            return JSON.stringify({ status: 'notFound' });
          }

          const el = target.el;
          el.scrollIntoView({ behavior: 'smooth', block: 'center' });
          el.focus();

          if (el.tagName === 'TEXTAREA' || el.tagName === 'INPUT') {
            const proto = el.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
            const setter = Object.getOwnPropertyDescriptor(proto, 'value')?.set;
            if (setter) {
              setter.call(el, text);
            } else {
              el.value = text;
            }
            el.dispatchEvent(new Event('input', { bubbles: true }));
            el.dispatchEvent(new Event('change', { bubbles: true }));
            return JSON.stringify({ status: 'inserted', selector: target.selector });
          }

          if (el.isContentEditable) {
            try {
              const sel = window.getSelection();
              const range = document.createRange();
              range.selectNodeContents(el);
              sel.removeAllRanges();
              sel.addRange(range);
              const ok = document.execCommand('insertText', false, text);
              if (!ok) {
                el.textContent = text;
                el.dispatchEvent(new InputEvent('input', { bubbles: true, data: text, inputType: 'insertText' }));
              }
              return JSON.stringify({ status: 'inserted', selector: target.selector });
            } catch (e) {
              el.textContent = text;
              el.dispatchEvent(new Event('input', { bubbles: true }));
              return JSON.stringify({ status: 'inserted', selector: target.selector });
            }
          }

          return JSON.stringify({ status: 'notFound' });
        })();
        """
    }

    public static let selectedTextScript = """
    (() => {
      return (window.getSelection ? String(window.getSelection()) : '').trim();
    })();
    """

    private static func encodeJSON<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        if let data = try? encoder.encode(value),
           let str = String(data: data, encoding: .utf8) {
            return str
        }
        return "\"\""
    }
}
