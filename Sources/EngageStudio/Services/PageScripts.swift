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
          const allTexts = (sel, limit = 12, root = document) => {
            if (!sel) return [];
            try {
              return Array.from(root.querySelectorAll(sel))
                .map(el => textOf(el))
                .filter(t => t.length > 10)
                .slice(0, limit);
            } catch (_) { return []; }
          };

          const selectionObj = window.getSelection ? window.getSelection() : null;
          const selectedText = clean(selectionObj ? String(selectionObj) : '');
          const selectionAnchorEl = selectionObj && selectionObj.anchorNode
            ? (selectionObj.anchorNode.nodeType === 1 ? selectionObj.anchorNode : selectionObj.anchorNode.parentElement)
            : null;

          let result = {
            url: location.href,
            pageTitle: document.title || '',
            pageKind: 'genericPage',
            title: '',
            body: '',
            author: '',
            community: '',
            flair: '',
            score: '',
            linkURL: '',
            communityDescription: '',
            communityRules: [],
            selectedText,
            comments: [],
            commentNodes: [],
            focusedCommentId: '',
            feedPosts: [],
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
            } catch (_) {}
          }

          if (kind === 'reddit') {
            const subMatch = location.pathname.match(/\\/r\\/([^\\/]+)/i);
            if (subMatch) result.community = 'r/' + subMatch[1];

            const commentPermalinkMatch = location.pathname.match(/\\/comments\\/[^\\/]+\\/(?:[^\\/]+\\/)?(?:comment\\/)?([a-z0-9]+)/i);
            const isCommentsRoute = location.pathname.includes('/comments/');
            const isSingleCommentRoute = location.pathname.includes('/comment/');
            result.isCommentView = isSingleCommentRoute;
            result.pageKind = isSingleCommentRoute
              ? 'commentPermalink'
              : (isCommentsRoute ? 'postDetail' : (subMatch ? 'channelFeed' : 'genericPage'));

            // Extract community description & sidebar rules (works on both feed & post pages).
            result.communityDescription = firstText(
              'shreddit-subreddit-header [slot="description"], [data-testid="subreddit-description"], aside .md, .side .usertext-body .md, meta[name="description"]'
            ).slice(0, 1200);
            result.communityRules = allTexts(
              'faceplate-expandable-section-helper summary, [data-testid="subreddit-rule-title"], .side ol li',
              8
            ).map(r => r.slice(0, 180));

            if (result.pageKind === 'channelFeed') {
              const shPosts = Array.from(document.querySelectorAll('shreddit-post'));
              if (shPosts.length > 0) {
                result.feedPosts = shPosts.slice(0, 12).map((p, idx) => {
                  const pTitle = clean(p.getAttribute('post-title')) || firstText('a[slot="title"], h3', p);
                  const pAuthor = clean(p.getAttribute('author'));
                  const pScore = clean(p.getAttribute('score'));
                  const pFlair = firstText('shreddit-post-flair, [slot="post-flair"]', p);
                  const pLink = p.getAttribute('permalink')
                    ? new URL(p.getAttribute('permalink'), location.origin).href
                    : (p.querySelector('a[slot="full-post-link"]')?.href || '');
                  return {
                    id: clean(p.getAttribute('id')) || ('fp-' + idx),
                    title: pTitle.slice(0, 220),
                    author: pAuthor,
                    flair: pFlair.slice(0, 60),
                    score: pScore ? (pScore + ' pts') : '',
                    url: pLink
                  };
                }).filter(p => p.title.length > 0);
              } else {
                const oldPosts = Array.from(document.querySelectorAll('.thing.link'));
                result.feedPosts = oldPosts.slice(0, 12).map((p, idx) => ({
                  id: clean(p.getAttribute('data-fullname')) || ('fp-' + idx),
                  title: firstText('a.title', p).slice(0, 220),
                  author: firstText('a.author', p),
                  flair: firstText('.linkflairlabel', p).slice(0, 60),
                  score: firstText('.score.unvoted', p),
                  url: p.querySelector('a.comments')?.href || p.querySelector('a.title')?.href || ''
                })).filter(p => p.title.length > 0);
              }
              result.title = result.community || document.title;
            } else {
              const post = document.querySelector('shreddit-post');
              if (post) {
                result.title = clean(post.getAttribute('post-title')) || firstText('h1, [slot="title"]', post);
                result.author = clean(post.getAttribute('author')) || firstText('[slot="authorName"]', post);
                result.body = firstText('[slot="text-body"], [id$="-post-rtjson-content"]', post);
                result.score = clean(post.getAttribute('score'));
                result.flair = firstText('shreddit-post-flair, [slot="post-flair"]', post);
                const contentHref = clean(post.getAttribute('content-href'));
                if (contentHref && !contentHref.includes('reddit.com/r/')) {
                  result.linkURL = contentHref;
                }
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

              const opLower = (result.author || '').toLowerCase();
              const targetHint = isSingleCommentRoute && commentPermalinkMatch ? commentPermalinkMatch[1].toLowerCase() : '';

              // New Reddit nested <shreddit-comment> tree
              const shComments = Array.from(document.querySelectorAll('shreddit-comment'));
              if (shComments.length > 0) {
                const seenIds = new Set();
                for (let i = 0; i < shComments.length && result.commentNodes.length < 60; i++) {
                  const c = shComments[i];
                  const cid = clean(c.getAttribute('thingid')) || ('rc-' + i);
                  if (seenIds.has(cid)) continue;
                  const txt = firstText('[slot="comment"], div[id$="-comment-rtjson-content"]', c);
                  if (!txt) continue;
                  seenIds.add(cid);

                  const who = clean(c.getAttribute('author'));
                  const attrParent = clean(c.getAttribute('parentid'));
                  const domParentEl = c.parentElement ? c.parentElement.closest('shreddit-comment') : null;
                  const domParentId = domParentEl ? clean(domParentEl.getAttribute('thingid')) : '';
                  const rawParent = (attrParent && attrParent.startsWith('t1_')) ? attrParent : domParentId;
                  const depthAttr = parseInt(c.getAttribute('depth') || '', 10);
                  let depth = Number.isFinite(depthAttr) ? depthAttr : 0;
                  if (!Number.isFinite(depthAttr) && domParentEl) {
                    let walk = domParentEl;
                    while (walk) {
                      depth += 1;
                      walk = walk.parentElement ? walk.parentElement.closest('shreddit-comment') : null;
                    }
                  }
                  const score = clean(c.getAttribute('score'));
                  const timeEl = c.querySelector('faceplate-timeago, time');
                  const ts = clean(timeEl ? (timeEl.textContent || timeEl.getAttribute('title')) : '');
                  const isOP = !!opLower && who.toLowerCase() === opLower;
                  const matchesPermalink = !!targetHint && (cid.toLowerCase() === ('t1_' + targetHint) || cid.toLowerCase().endsWith(targetHint));
                  const matchesSelection = !!(selectionAnchorEl && c.contains(selectionAnchorEl) && selectedText.length > 0);
                  const isFocused = matchesPermalink || matchesSelection;
                  if (isFocused && !result.focusedCommentId) {
                    result.focusedCommentId = cid;
                  }

                  result.commentNodes.push({
                    id: cid,
                    parentId: rawParent || null,
                    author: who,
                    body: txt.slice(0, 1800),
                    depth: Math.max(0, depth),
                    score: score ? (score + ' pts') : '',
                    timestamp: ts.slice(0, 32),
                    isOP,
                    isFocused
                  });
                }
              } else {
                // Old Reddit nested .thing.comment tree
                const oldComments = Array.from(document.querySelectorAll('.commentarea .thing.comment'));
                for (let i = 0; i < oldComments.length && result.commentNodes.length < 60; i++) {
                  const c = oldComments[i];
                  const cid = clean(c.getAttribute('data-fullname')) || ('oc-' + i);
                  const entry = c.querySelector(':scope > .entry');
                  const txt = firstText('.usertext-body .md', entry || c);
                  if (!txt) continue;
                  const who = firstText('a.author', entry || c);
                  const parentComment = c.parentElement ? c.parentElement.closest('.thing.comment') : null;
                  const parentId = parentComment ? clean(parentComment.getAttribute('data-fullname')) : null;
                  let depth = 0;
                  let walk = parentComment;
                  while (walk) {
                    depth += 1;
                    walk = walk.parentElement ? walk.parentElement.closest('.thing.comment') : null;
                  }
                  const score = firstText('.score.unvoted', entry || c);
                  const ts = firstText('time', entry || c);
                  const isOP = !!opLower && who.toLowerCase() === opLower;
                  const matchesSelection = !!(selectionAnchorEl && c.contains(selectionAnchorEl) && selectedText.length > 0);
                  const matchesPermalink = !!targetHint && cid.toLowerCase().endsWith(targetHint);
                  const isFocused = matchesPermalink || matchesSelection;
                  if (isFocused && !result.focusedCommentId) {
                    result.focusedCommentId = cid;
                  }
                  result.commentNodes.push({
                    id: cid,
                    parentId,
                    author: who,
                    body: txt.slice(0, 1800),
                    depth,
                    score,
                    timestamp: ts.slice(0, 32),
                    isOP,
                    isFocused
                  });
                }
              }
              result.comments = result.commentNodes.slice(0, 10).map(n => (n.author ? n.author + ': ' : '') + n.body);
            }
          } else if (kind === 'hackerNews') {
            result.community = 'Hacker News';
            const isItem = location.pathname.includes('/item') && location.search.includes('id=');
            result.isCommentView = isItem;
            result.pageKind = isItem ? 'postDetail' : 'channelFeed';

            if (!isItem) {
              const stories = Array.from(document.querySelectorAll('tr.athing'));
              result.feedPosts = stories.slice(0, 12).map((row, idx) => {
                const sub = row.nextElementSibling;
                const link = row.querySelector('.titleline > a');
                return {
                  id: clean(row.getAttribute('id')) || ('hn-' + idx),
                  title: textOf(link).slice(0, 220),
                  author: firstText('.hnuser', sub || document),
                  flair: firstText('.sitestr', row),
                  score: firstText('.score', sub || document),
                  url: link?.href || ''
                };
              }).filter(p => p.title.length > 0);
              result.title = 'Hacker News';
            } else {
              result.title = firstText('.fatitem .titleline > a, .titleline > a');
              result.author = firstText('.fatitem .hnuser');
              result.body = firstText('.fatitem .toptext');
              result.score = firstText('.fatitem .score');
              const extLink = document.querySelector('.fatitem .titleline > a')?.href || '';
              if (extLink && !extLink.includes('news.ycombinator.com')) {
                result.linkURL = extLink;
              }

              const opLower = (result.author || '').toLowerCase();
              const rows = Array.from(document.querySelectorAll('.comtr'));
              const parentStack = [];
              for (let i = 0; i < rows.length && result.commentNodes.length < 60; i++) {
                const row = rows[i];
                const cid = clean(row.getAttribute('id')) || ('hn-' + i);
                const txt = firstText('.commtext', row);
                if (!txt) continue;
                const who = firstText('.hnuser', row);
                const ts = firstText('.age', row);
                const indentImg = row.querySelector('.ind img');
                const indentWidth = indentImg ? parseInt(indentImg.getAttribute('width') || '0', 10) : 0;
                const depth = Math.max(0, Math.round(indentWidth / 40));
                const parentId = depth > 0 && parentStack[depth - 1] ? parentStack[depth - 1] : null;
                parentStack[depth] = cid;
                parentStack.length = depth + 1;

                const isFocused = !!(selectionAnchorEl && row.contains(selectionAnchorEl) && selectedText.length > 0);
                if (isFocused && !result.focusedCommentId) result.focusedCommentId = cid;

                result.commentNodes.push({
                  id: cid,
                  parentId,
                  author: who,
                  body: txt.slice(0, 1800),
                  depth,
                  score: '',
                  timestamp: ts.slice(0, 32),
                  isOP: !!opLower && who.toLowerCase() === opLower,
                  isFocused
                });
              }
              result.comments = result.commentNodes.slice(0, 10).map(n => (n.author ? n.author + ': ' : '') + n.body);
            }
          } else if (kind === 'xTwitter') {
            result.community = 'X / Twitter';
            const isStatus = location.pathname.includes('/status/');
            result.isCommentView = isStatus;
            result.pageKind = isStatus ? 'postDetail' : 'channelFeed';
            const tweets = Array.from(document.querySelectorAll('article[data-testid="tweet"]'));

            if (!isStatus) {
              result.communityDescription = firstText('[data-testid="UserDescription"]').slice(0, 600);
              result.feedPosts = tweets.slice(0, 10).map((t, idx) => ({
                id: 'tw-' + idx,
                title: firstText('[data-testid="tweetText"]', t).slice(0, 220),
                author: firstText('[data-testid="User-Name"]', t).replace(/\\n+/g, ' ').slice(0, 60),
                flair: '',
                score: '',
                url: t.querySelector('a[href*="/status/"]')?.href || ''
              })).filter(p => p.title.length > 0);
            } else if (tweets.length > 0) {
              const primary = tweets[0];
              result.author = firstText('[data-testid="User-Name"]', primary).replace(/\\n+/g, ' ');
              result.body = firstText('[data-testid="tweetText"]', primary);
              result.title = result.body.slice(0, 110);
              const opLower = result.author.toLowerCase();

              let prevId = null;
              for (let i = 1; i < tweets.length && result.commentNodes.length < 40; i++) {
                const t = tweets[i];
                const txt = firstText('[data-testid="tweetText"]', t);
                if (!txt) continue;
                const who = firstText('[data-testid="User-Name"]', t).replace(/\\n+/g, ' ');
                const link = t.querySelector('a[href*="/status/"]')?.getAttribute('href') || '';
                const cid = link || ('tw-reply-' + i);
                const isOP = !!opLower && who.toLowerCase() === opLower;
                const isFocused = !!(selectionAnchorEl && t.contains(selectionAnchorEl) && selectedText.length > 0);
                if (isFocused && !result.focusedCommentId) result.focusedCommentId = cid;

                result.commentNodes.push({
                  id: cid,
                  parentId: isOP ? prevId : null,
                  author: who,
                  body: txt.slice(0, 1200),
                  depth: isOP && prevId ? 1 : 0,
                  score: '',
                  timestamp: firstText('time', t).slice(0, 32),
                  isOP,
                  isFocused
                });
                prevId = cid;
              }
              result.comments = result.commentNodes.slice(0, 10).map(n => (n.author ? n.author + ': ' : '') + n.body);
            }
          } else if (kind === 'linkedIn') {
            result.community = 'LinkedIn';
            const post = document.querySelector('.feed-shared-update-v2, .update-components-text, main article');
            result.pageKind = post ? 'postDetail' : 'channelFeed';
            if (post) {
              result.author = firstText('.update-components-actor__name, .feed-shared-actor__name', post);
              result.body = firstText('.update-components-text, .feed-shared-update-v2__description', post) || textOf(post);
              result.title = result.body.slice(0, 110);
            }
            const commentEls = Array.from(document.querySelectorAll('.comments-comment-item, .comments-comment-entity'));
            for (let i = 0; i < commentEls.length && result.commentNodes.length < 30; i++) {
              const el = commentEls[i];
              const txt = firstText('.comments-comment-item__main-content, .comments-comment-entity__content', el);
              if (!txt) continue;
              const who = firstText('.comments-post-meta__name-text, .comments-comment-meta__description-title', el);
              const isReply = el.classList.contains('comments-reply-item') || !!el.closest('.comments-replies-list');
              result.commentNodes.push({
                id: 'li-' + i,
                parentId: isReply && result.commentNodes.length > 0 ? result.commentNodes[result.commentNodes.length - 1].id : null,
                author: who,
                body: txt.slice(0, 1400),
                depth: isReply ? 1 : 0,
                score: '',
                timestamp: '',
                isOP: false,
                isFocused: !!(selectionAnchorEl && el.contains(selectionAnchorEl) && selectedText.length > 0)
              });
            }
            result.comments = result.commentNodes.slice(0, 8).map(n => (n.author ? n.author + ': ' : '') + n.body);
          } else if (kind === 'github') {
            const parts = location.pathname.split('/').filter(Boolean);
            if (parts.length >= 2) result.community = parts[0] + '/' + parts[1];
            const isThread = /\\/(issues|pull|discussions)\\/\\d+/.test(location.pathname);
            result.isCommentView = isThread;
            result.pageKind = isThread ? 'postDetail' : 'channelFeed';
            result.communityDescription = firstText('.Layout-sidebar p.f4, [data-pjax] p.f4, meta[name="description"]').slice(0, 800);

            if (!isThread) {
              const rows = Array.from(document.querySelectorAll('.js-issue-row, [data-testid="issue-pr-title-link"]'));
              result.feedPosts = rows.slice(0, 12).map((row, idx) => {
                const a = row.tagName === 'A' ? row : row.querySelector('a.js-navigation-open, a[data-hovercard-type]');
                return {
                  id: 'gh-' + idx,
                  title: textOf(a).slice(0, 220),
                  author: firstText('.opened-by a', row),
                  flair: firstText('.IssueLabel', row),
                  score: '',
                  url: a?.href || ''
                };
              }).filter(p => p.title.length > 0);
              result.title = result.community || document.title;
            } else {
              result.title = firstText('.js-issue-title, bdi.js-issue-title, h1');
              result.author = firstText('.gh-header-meta .author, .timeline-comment-header .author');
              const opLower = (result.author || '').toLowerCase();
              const groups = Array.from(document.querySelectorAll('.timeline-comment-group, .js-comment-container'));
              if (groups.length > 0) {
                result.body = firstText('.comment-body, .markdown-body', groups[0]);
                for (let i = 1; i < groups.length && result.commentNodes.length < 50; i++) {
                  const g = groups[i];
                  const txt = firstText('.comment-body, .markdown-body', g);
                  if (!txt) continue;
                  const who = firstText('.author', g);
                  const cid = clean(g.getAttribute('id')) || ('gh-c-' + i);
                  const ts = firstText('relative-time', g);
                  const isFocused = !!(selectionAnchorEl && g.contains(selectionAnchorEl) && selectedText.length > 0);
                  if (isFocused && !result.focusedCommentId) result.focusedCommentId = cid;
                  result.commentNodes.push({
                    id: cid,
                    parentId: null,
                    author: who,
                    body: txt.slice(0, 1800),
                    depth: 0,
                    score: '',
                    timestamp: ts.slice(0, 32),
                    isOP: !!opLower && who.toLowerCase() === opLower,
                    isFocused
                  });
                }
              } else {
                const bodies = allTexts('.comment-body, .markdown-body', 12);
                if (bodies.length > 0) {
                  result.body = bodies[0];
                  result.commentNodes = bodies.slice(1).map((b, idx) => ({
                    id: 'gh-c-' + idx,
                    parentId: null,
                    author: '',
                    body: b.slice(0, 1800),
                    depth: 0,
                    score: '',
                    timestamp: '',
                    isOP: false,
                    isFocused: false
                  }));
                }
              }
              result.comments = result.commentNodes.slice(0, 10).map(n => (n.author ? n.author + ': ' : '') + n.body);
            }
          } else {
            result.title = firstText(selectors.titleSelector) || document.title;
            result.author = firstText(selectors.authorSelector);
            result.body = firstText(selectors.bodySelector) || clean(document.body ? document.body.innerText : '').slice(0, 5000);
            const rawComments = allTexts(selectors.commentSelector, 15);
            result.comments = rawComments;
            result.commentNodes = rawComments.map((txt, idx) => ({
              id: 'gen-' + idx,
              parentId: null,
              author: '',
              body: txt.slice(0, 1400),
              depth: 0,
              score: '',
              timestamp: '',
              isOP: false,
              isFocused: false
            }));
            result.community = location.hostname.replace(/^www\\./, '');
            result.pageKind = 'genericPage';
          }

          if (!result.body && result.pageKind !== 'channelFeed' && kind !== 'genericWeb') {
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

    /// Scrolls the chosen comment into view and pulses a clean visual highlight outline.
    public static func highlightCommentScript(commentId: String, platform: Platform) -> String {
        let idJSON = encodeJSON(commentId)
        let kindJSON = encodeJSON(platform.extractorKind.rawValue)

        return """
        (() => {
          const cid = \(idJSON);
          const kind = \(kindJSON);
          if (!cid) return false;

          let el = null;
          if (kind === 'reddit') {
            el = document.querySelector('shreddit-comment[thingid="' + CSS.escape(cid) + '"]')
              || document.querySelector('.thing.comment[data-fullname="' + CSS.escape(cid) + '"]');
          } else if (kind === 'hackerNews' || kind === 'github') {
            el = document.getElementById(cid);
          } else if (kind === 'xTwitter') {
            const link = document.querySelector('a[href="' + CSS.escape(cid) + '"]');
            el = link ? link.closest('article[data-testid="tweet"]') : null;
          }
          if (!el) return false;

          el.scrollIntoView({ behavior: 'smooth', block: 'center' });
          const prevOutline = el.style.outline;
          const prevOffset = el.style.outlineOffset;
          const prevRadius = el.style.borderRadius;
          el.style.outline = '2px solid #FF4500';
          el.style.outlineOffset = '3px';
          el.style.borderRadius = '8px';
          setTimeout(() => {
            el.style.outline = prevOutline;
            el.style.outlineOffset = prevOffset;
            el.style.borderRadius = prevRadius;
          }, 1800);
          return true;
        })();
        """
    }

    /// Starts an interactive hover-and-click picker directly inside the active webpage so the user
    /// can click any nested comment (or feed post) to target it in Studio.
    public static func startPickerScript(platform: Platform, mode: String) -> String {
        let kindJSON = encodeJSON(platform.extractorKind.rawValue)
        let modeJSON = encodeJSON(mode)

        return """
        (() => {
          if (window.__esStopPicker) { window.__esStopPicker(false); }

          const kind = \(kindJSON);
          const mode = \(modeJSON);
          const clean = (s) => (s || '').replace(/\\s+/g, ' ').trim();

          const overlay = document.createElement('div');
          overlay.id = '__es_picker_box';
          overlay.setAttribute('style', [
            'position:fixed', 'pointer-events:none', 'z-index:2147483646',
            'border:2px solid #FF4500', 'background:rgba(255,69,0,0.08)',
            'border-radius:8px', 'transition:all 80ms ease', 'display:none'
          ].join(';'));

          const badge = document.createElement('div');
          badge.id = '__es_picker_badge';
          badge.setAttribute('style', [
            'position:fixed', 'pointer-events:none', 'z-index:2147483647',
            'background:#111827', 'color:#FFFFFF', 'font:600 12px -apple-system,sans-serif',
            'padding:5px 10px', 'border-radius:999px', 'box-shadow:0 4px 14px rgba(0,0,0,0.35)',
            'display:none', 'max-width:340px', 'white-space:nowrap', 'overflow:hidden', 'text-overflow:ellipsis'
          ].join(';'));

          const banner = document.createElement('div');
          banner.id = '__es_picker_banner';
          banner.textContent = mode === 'post'
            ? 'Engage Studio: Click any post on the page to use as inspiration · Press Esc to cancel'
            : 'Engage Studio: Click any comment on the page to reply to its thread · Press Esc to cancel';
          banner.setAttribute('style', [
            'position:fixed', 'top:10px', 'left:50%', 'transform:translateX(-50%)',
            'z-index:2147483647', 'background:#111827', 'color:#FFFFFF',
            'font:600 12.5px -apple-system,sans-serif', 'padding:8px 16px',
            'border-radius:999px', 'box-shadow:0 6px 20px rgba(0,0,0,0.4)',
            'border:1px solid rgba(255,255,255,0.16)', 'pointer-events:none'
          ].join(';'));

          document.documentElement.appendChild(overlay);
          document.documentElement.appendChild(badge);
          document.documentElement.appendChild(banner);

          let hovered = null;

          const resolveTarget = (rawEl) => {
            if (!rawEl || rawEl.nodeType !== 1) return null;
            if (mode === 'post') {
              if (kind === 'reddit') {
                const p = rawEl.closest('shreddit-post, .thing.link');
                if (p) {
                  const title = clean(p.getAttribute('post-title') || p.querySelector('a[slot="title"], a.title, h3')?.textContent);
                  const author = clean(p.getAttribute('author') || p.querySelector('a.author')?.textContent);
                  const permalink = p.getAttribute('permalink')
                    ? new URL(p.getAttribute('permalink'), location.origin).href
                    : (p.querySelector('a[slot="full-post-link"], a.comments')?.href || location.href);
                  return { el: p, kind: 'post', id: clean(p.getAttribute('id') || p.getAttribute('data-fullname')), author, title, url: permalink, label: 'Use post: ' + title.slice(0, 48) };
                }
              } else if (kind === 'hackerNews') {
                const row = rawEl.closest('tr.athing');
                if (row) {
                  const a = row.querySelector('.titleline > a');
                  const title = clean(a?.textContent);
                  return { el: row, kind: 'post', id: clean(row.getAttribute('id')), author: '', title, url: a?.href || '', label: 'Use story: ' + title.slice(0, 48) };
                }
              } else if (kind === 'xTwitter') {
                const t = rawEl.closest('article[data-testid="tweet"]');
                if (t) {
                  const txt = clean(t.querySelector('[data-testid="tweetText"]')?.textContent);
                  const author = clean(t.querySelector('[data-testid="User-Name"]')?.textContent);
                  return { el: t, kind: 'post', id: t.querySelector('a[href*="/status/"]')?.getAttribute('href') || '', author, title: txt.slice(0, 140), url: t.querySelector('a[href*="/status/"]')?.href || '', label: 'Use post by ' + author.slice(0, 28) };
                }
              }
            }

            if (kind === 'reddit') {
              const c = rawEl.closest('shreddit-comment, .thing.comment');
              if (c) {
                const cid = clean(c.getAttribute('thingid') || c.getAttribute('data-fullname'));
                const author = clean(c.getAttribute('author') || c.querySelector(':scope > .entry a.author')?.textContent);
                const depth = c.getAttribute('depth') || '0';
                const body = clean((c.querySelector('[slot="comment"], div[id$="-comment-rtjson-content"], :scope > .entry .usertext-body .md')?.innerText) || '');
                return { el: c, kind: 'comment', id: cid, author, body: body.slice(0, 1800), label: 'Reply to ' + (author ? 'u/' + author : 'comment') + ' (depth ' + depth + ')' };
              }
            } else if (kind === 'hackerNews') {
              const row = rawEl.closest('.comtr');
              if (row) {
                const cid = clean(row.getAttribute('id'));
                const author = clean(row.querySelector('.hnuser')?.textContent);
                const body = clean(row.querySelector('.commtext')?.innerText || '');
                return { el: row, kind: 'comment', id: cid, author, body: body.slice(0, 1800), label: 'Reply to ' + (author || 'comment') };
              }
            } else if (kind === 'xTwitter') {
              const t = rawEl.closest('article[data-testid="tweet"]');
              if (t) {
                const cid = t.querySelector('a[href*="/status/"]')?.getAttribute('href') || '';
                const author = clean(t.querySelector('[data-testid="User-Name"]')?.textContent);
                const body = clean(t.querySelector('[data-testid="tweetText"]')?.innerText || '');
                return { el: t, kind: 'comment', id: cid, author, body: body.slice(0, 1200), label: 'Reply to ' + author.slice(0, 32) };
              }
            } else if (kind === 'github') {
              const g = rawEl.closest('.timeline-comment-group, .js-comment-container');
              if (g) {
                const cid = clean(g.getAttribute('id'));
                const author = clean(g.querySelector('.author')?.textContent);
                const body = clean(g.querySelector('.comment-body, .markdown-body')?.innerText || '');
                return { el: g, kind: 'comment', id: cid, author, body: body.slice(0, 1800), label: 'Reply to @' + (author || 'comment') };
              }
            } else if (kind === 'linkedIn') {
              const c = rawEl.closest('.comments-comment-item, .comments-comment-entity');
              if (c) {
                const author = clean(c.querySelector('.comments-post-meta__name-text, .comments-comment-meta__description-title')?.textContent);
                const body = clean(c.querySelector('.comments-comment-item__main-content, .comments-comment-entity__content')?.innerText || '');
                return { el: c, kind: 'comment', id: '', author, body: body.slice(0, 1400), label: 'Reply to ' + (author || 'comment') };
              }
            }
            return null;
          };

          const onMove = (e) => {
            const hit = resolveTarget(e.target);
            hovered = hit;
            if (!hit) {
              overlay.style.display = 'none';
              badge.style.display = 'none';
              return;
            }
            const rect = hit.el.getBoundingClientRect();
            overlay.style.display = 'block';
            overlay.style.left = rect.left + 'px';
            overlay.style.top = rect.top + 'px';
            overlay.style.width = rect.width + 'px';
            overlay.style.height = Math.min(rect.height, window.innerHeight * 0.7) + 'px';

            badge.style.display = 'block';
            badge.textContent = hit.label;
            badge.style.left = Math.max(10, Math.min(rect.left + 8, window.innerWidth - 350)) + 'px';
            badge.style.top = Math.max(46, rect.top - 28) + 'px';
          };

          const onClick = (e) => {
            const hit = resolveTarget(e.target) || hovered;
            if (!hit) return;
            e.preventDefault();
            e.stopPropagation();
            e.stopImmediatePropagation();
            cleanup(false);
            try {
              window.webkit?.messageHandlers?.studioPicker?.postMessage({
                type: 'picked',
                kind: hit.kind,
                id: hit.id || '',
                author: hit.author || '',
                title: hit.title || '',
                body: hit.body || '',
                url: hit.url || ''
              });
            } catch (_) {}
          };

          const onKey = (e) => {
            if (e.key === 'Escape') {
              e.preventDefault();
              cleanup(true);
            }
          };

          const cleanup = (notifyCancel) => {
            document.removeEventListener('mousemove', onMove, true);
            document.removeEventListener('click', onClick, true);
            document.removeEventListener('keydown', onKey, true);
            overlay.remove();
            badge.remove();
            banner.remove();
            delete window.__esStopPicker;
            if (notifyCancel) {
              try {
                window.webkit?.messageHandlers?.studioPicker?.postMessage({ type: 'cancelled' });
              } catch (_) {}
            }
          };

          window.__esStopPicker = cleanup;
          document.addEventListener('mousemove', onMove, true);
          document.addEventListener('click', onClick, true);
          document.addEventListener('keydown', onKey, true);
        })();
        """
    }

    public static let stopPickerScript = """
    (() => {
      if (window.__esStopPicker) { window.__esStopPicker(false); }
    })();
    """

    public static func insertTextScript(
        text: String,
        platform: Platform,
        targetCommentId: String? = nil,
        postTitle: String? = nil
    ) -> String {
        let textJSON = encodeJSON(text)
        let titleJSON = encodeJSON(postTitle ?? "")
        let targetIdJSON = encodeJSON(targetCommentId ?? "")
        let kindJSON = encodeJSON(platform.extractorKind.rawValue)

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
            candidates.append(contentsOf: ["textarea[name='comment[body]']", "textarea#new_comment_field", "textarea[name='issue[body]']", "textarea"])
        case .genericWeb:
            candidates.append(contentsOf: ["textarea", "[contenteditable='true'][role='textbox']", "[contenteditable='true']"])
        }
        let candidatesJSON = encodeJSON(candidates)

        return """
        (() => {
          const text = \(textJSON);
          const postTitle = \(titleJSON);
          const targetCommentId = \(targetIdJSON);
          const kind = \(kindJSON);
          const selectors = \(candidatesJSON);

          const isVisible = (el) => {
            if (!el) return false;
            const rect = el.getBoundingClientRect();
            const style = window.getComputedStyle(el);
            return rect.width > 10 && rect.height > 10 && style.visibility !== 'hidden' && style.display !== 'none';
          };

          const fillElement = (el, value) => {
            el.scrollIntoView({ behavior: 'smooth', block: 'center' });
            el.focus();
            if (el.tagName === 'TEXTAREA' || el.tagName === 'INPUT') {
              const proto = el.tagName === 'TEXTAREA' ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
              const setter = Object.getOwnPropertyDescriptor(proto, 'value')?.set;
              if (setter) { setter.call(el, value); } else { el.value = value; }
              el.dispatchEvent(new Event('input', { bubbles: true }));
              el.dispatchEvent(new Event('change', { bubbles: true }));
              return true;
            }
            if (el.isContentEditable) {
              try {
                const sel = window.getSelection();
                const range = document.createRange();
                range.selectNodeContents(el);
                sel.removeAllRanges();
                sel.addRange(range);
                const ok = document.execCommand('insertText', false, value);
                if (!ok) {
                  el.textContent = value;
                  el.dispatchEvent(new InputEvent('input', { bubbles: true, data: value, inputType: 'insertText' }));
                }
                return true;
              } catch (_) {
                el.textContent = value;
                el.dispatchEvent(new Event('input', { bubbles: true }));
                return true;
              }
            }
            return false;
          };

          // If inserting a New Post with a title on a submit form, populate title first if visible.
          let titleFilled = false;
          if (postTitle && postTitle.length > 0) {
            const titleSelectors = [
              'textarea[name="title"]',
              'input[name="title"]',
              'input[name="issue[title]"]',
              'faceplate-textarea-input[name="title"] textarea'
            ];
            for (const sel of titleSelectors) {
              try {
                const hit = Array.from(document.querySelectorAll(sel)).find(isVisible);
                if (hit && fillElement(hit, postTitle)) {
                  titleFilled = true;
                  break;
                }
              } catch (_) {}
            }
          }

          // If a specific nested comment is targeted, prefer an open composer inside that comment.
          let rootScope = document;
          if (targetCommentId) {
            let commentEl = null;
            if (kind === 'reddit') {
              commentEl = document.querySelector('shreddit-comment[thingid="' + CSS.escape(targetCommentId) + '"]')
                || document.querySelector('.thing.comment[data-fullname="' + CSS.escape(targetCommentId) + '"]');
            } else if (kind === 'hackerNews' || kind === 'github') {
              commentEl = document.getElementById(targetCommentId);
            }
            if (commentEl) {
              for (const sel of selectors) {
                try {
                  const localHit = Array.from(commentEl.querySelectorAll(sel)).find(isVisible);
                  if (localHit && fillElement(localHit, text)) {
                    return JSON.stringify({ status: 'inserted', selector: 'comment composer (' + targetCommentId + ')' });
                  }
                } catch (_) {}
              }
            }
          }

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
            if (titleFilled) {
              return JSON.stringify({ status: 'inserted', selector: 'title field' });
            }
            return JSON.stringify({ status: 'notFound' });
          }

          if (fillElement(target.el, text)) {
            return JSON.stringify({
              status: 'inserted',
              selector: titleFilled ? ('title + ' + target.selector) : target.selector
            });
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
