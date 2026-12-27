var FoliateHost = (() => {
  var __defProp = Object.defineProperty;
  var __getOwnPropNames = Object.getOwnPropertyNames;
  var __esm = (fn, res) => function __init() {
    return fn && (res = (0, fn[__getOwnPropNames(fn)[0]])(fn = 0)), res;
  };
  var __export = (target, all) => {
    for (var name in all)
      __defProp(target, name, { get: all[name], enumerable: true });
  };

  // epubcfi.js
  var findIndices, splitAt, concatArrays, isNumber, isCFI, escapeCFI, wrap, unwrap, lift, joinIndir, tokenizer, findTokens, parser, parserIndir, parse, partToString, toInnerString, toString, collapse, buildRange, isTextNode, isElementNode, getChildNodes, indexChildNodes, partsToNode, nodeToParts, fromRange, toRange, fromElements, toElement, fake;
  var init_epubcfi = __esm({
    "epubcfi.js"() {
      findIndices = (arr, f2) => arr.map((x3, i2, a2) => f2(x3, i2, a2) ? i2 : null).filter((x3) => x3 != null);
      splitAt = (arr, is2) => [-1, ...is2, arr.length].reduce(({ xs, a: a2 }, b2) => ({ xs: xs?.concat([arr.slice(a2 + 1, b2)]) ?? [], a: b2 }), {}).xs;
      concatArrays = (a2, b2) => a2.slice(0, -1).concat([a2[a2.length - 1].concat(b2[0])]).concat(b2.slice(1));
      isNumber = /\d/;
      isCFI = /^epubcfi\((.*)\)$/;
      escapeCFI = (str) => str.replace(/[\^[\](),;=]/g, "^$&");
      wrap = (x3) => isCFI.test(x3) ? x3 : `epubcfi(${x3})`;
      unwrap = (x3) => x3.match(isCFI)?.[1] ?? x3;
      lift = (f2) => (...xs) => `epubcfi(${f2(...xs.map((x3) => x3.match(isCFI)?.[1] ?? x3))})`;
      joinIndir = lift((...xs) => xs.join("!"));
      tokenizer = (str) => {
        const tokens = [];
        let state, escape, value = "";
        const push = (x3) => (tokens.push(x3), state = null, value = "");
        const cat = (x3) => (value += x3, escape = false);
        for (const char of Array.from(str.trim()).concat("")) {
          if (char === "^" && !escape) {
            escape = true;
            continue;
          }
          if (state === "!") push(["!"]);
          else if (state === ",") push([","]);
          else if (state === "/" || state === ":") {
            if (isNumber.test(char)) {
              cat(char);
              continue;
            } else push([state, parseInt(value)]);
          } else if (state === "~") {
            if (isNumber.test(char) || char === ".") {
              cat(char);
              continue;
            } else push(["~", parseFloat(value)]);
          } else if (state === "@") {
            if (char === ":") {
              push(["@", parseFloat(value)]);
              state = "@";
              continue;
            }
            if (isNumber.test(char) || char === ".") {
              cat(char);
              continue;
            } else push(["@", parseFloat(value)]);
          } else if (state === "[") {
            if (char === ";" && !escape) {
              push(["[", value]);
              state = ";";
            } else if (char === "," && !escape) {
              push(["[", value]);
              state = "[";
            } else if (char === "]" && !escape) push(["[", value]);
            else cat(char);
            continue;
          } else if (state?.startsWith(";")) {
            if (char === "=" && !escape) {
              state = `;${value}`;
              value = "";
            } else if (char === ";" && !escape) {
              push([state, value]);
              state = ";";
            } else if (char === "]" && !escape) push([state, value]);
            else cat(char);
            continue;
          }
          if (char === "/" || char === ":" || char === "~" || char === "@" || char === "[" || char === "!" || char === ",") state = char;
        }
        return tokens;
      };
      findTokens = (tokens, x3) => findIndices(tokens, ([t2]) => t2 === x3);
      parser = (tokens) => {
        const parts = [];
        let state;
        for (const [type, val] of tokens) {
          if (type === "/") parts.push({ index: val });
          else {
            const last = parts[parts.length - 1];
            if (type === ":") last.offset = val;
            else if (type === "~") last.temporal = val;
            else if (type === "@") last.spatial = (last.spatial ?? []).concat(val);
            else if (type === ";s") last.side = val;
            else if (type === "[") {
              if (state === "/" && val) last.id = val;
              else {
                last.text = (last.text ?? []).concat(val);
                continue;
              }
            }
          }
          state = type;
        }
        return parts;
      };
      parserIndir = (tokens) => splitAt(tokens, findTokens(tokens, "!")).map(parser);
      parse = (cfi) => {
        const tokens = tokenizer(unwrap(cfi));
        const commas = findTokens(tokens, ",");
        if (!commas.length) return parserIndir(tokens);
        const [parent, start, end] = splitAt(tokens, commas).map(parserIndir);
        return { parent, start, end };
      };
      partToString = ({ index, id, offset, temporal, spatial, text, side }) => {
        const param = side ? `;s=${side}` : "";
        return `/${index}` + (id ? `[${escapeCFI(id)}${param}]` : "") + (offset != null && index % 2 ? `:${offset}` : "") + (temporal ? `~${temporal}` : "") + (spatial ? `@${spatial.join(":")}` : "") + (text || !id && side ? "[" + (text?.map(escapeCFI)?.join(",") ?? "") + param + "]" : "");
      };
      toInnerString = (parsed) => parsed.parent ? [parsed.parent, parsed.start, parsed.end].map(toInnerString).join(",") : parsed.map((parts) => parts.map(partToString).join("")).join("!");
      toString = (parsed) => wrap(toInnerString(parsed));
      collapse = (x3, toEnd) => typeof x3 === "string" ? toString(collapse(parse(x3), toEnd)) : x3.parent ? concatArrays(x3.parent, x3[toEnd ? "end" : "start"]) : x3;
      buildRange = (from, to) => {
        if (typeof from === "string") from = parse(from);
        if (typeof to === "string") to = parse(to);
        from = collapse(from);
        to = collapse(to, true);
        const localFrom = from[from.length - 1], localTo = to[to.length - 1];
        const localParent = [], localStart = [], localEnd = [];
        let pushToParent = true;
        const len = Math.max(localFrom.length, localTo.length);
        for (let i2 = 0; i2 < len; i2++) {
          const a2 = localFrom[i2], b2 = localTo[i2];
          pushToParent &&= a2?.index === b2?.index && !a2?.offset && !b2?.offset;
          if (pushToParent) localParent.push(a2);
          else {
            if (a2) localStart.push(a2);
            if (b2) localEnd.push(b2);
          }
        }
        const parent = from.slice(0, -1).concat([localParent]);
        return toString({ parent, start: [localStart], end: [localEnd] });
      };
      isTextNode = ({ nodeType }) => nodeType === 3 || nodeType === 4;
      isElementNode = ({ nodeType }) => nodeType === 1;
      getChildNodes = (node, filter3) => {
        const nodes = Array.from(node.childNodes).filter((node2) => isTextNode(node2) || isElementNode(node2));
        return filter3 ? nodes.map((node2) => {
          const accept = filter3(node2);
          if (accept === NodeFilter.FILTER_REJECT) return null;
          else if (accept === NodeFilter.FILTER_SKIP) return getChildNodes(node2, filter3);
          else return node2;
        }).flat().filter((x3) => x3) : nodes;
      };
      indexChildNodes = (node, filter3) => {
        const nodes = getChildNodes(node, filter3).reduce((arr, node2) => {
          let last = arr[arr.length - 1];
          if (!last) arr.push(node2);
          else if (isTextNode(node2)) {
            if (Array.isArray(last)) last.push(node2);
            else if (isTextNode(last)) arr[arr.length - 1] = [last, node2];
            else arr.push(node2);
          } else {
            if (isElementNode(last)) arr.push(null, node2);
            else arr.push(node2);
          }
          return arr;
        }, []);
        if (isElementNode(nodes[0])) nodes.unshift("first");
        if (isElementNode(nodes[nodes.length - 1])) nodes.push("last");
        nodes.unshift("before");
        nodes.push("after");
        return nodes;
      };
      partsToNode = (node, parts, filter3) => {
        const { id } = parts[parts.length - 1];
        if (id) {
          const el = node.ownerDocument.getElementById(id);
          if (el) return { node: el, offset: 0 };
        }
        for (const { index } of parts) {
          const newNode = node ? indexChildNodes(node, filter3)[index] : null;
          if (newNode === "first") return { node: node.firstChild ?? node };
          if (newNode === "last") return { node: node.lastChild ?? node };
          if (newNode === "before") return { node, before: true };
          if (newNode === "after") return { node, after: true };
          node = newNode;
        }
        const { offset } = parts[parts.length - 1];
        if (!Array.isArray(node)) return { node, offset };
        let sum = 0;
        for (const n2 of node) {
          const { length } = n2.nodeValue;
          if (sum + length >= offset) return { node: n2, offset: offset - sum };
          sum += length;
        }
      };
      nodeToParts = (node, offset, filter3) => {
        let { id, parentNode } = node;
        while (filter3 && parentNode && parentNode !== node.ownerDocument.documentElement && filter3(parentNode) === NodeFilter.FILTER_SKIP)
          parentNode = parentNode.parentNode;
        const indexed = indexChildNodes(parentNode, filter3);
        const index = indexed.findIndex((x3) => Array.isArray(x3) ? x3.some((x4) => x4 === node) : x3 === node);
        const chunk = indexed[index];
        if (Array.isArray(chunk)) {
          let sum = 0;
          for (const x3 of chunk) {
            if (x3 === node) {
              sum += offset;
              break;
            } else sum += x3.nodeValue.length;
          }
          offset = sum;
        }
        const part = { id, index, offset };
        return (parentNode !== node.ownerDocument.documentElement ? nodeToParts(parentNode, null, filter3).concat(part) : [part]).filter((x3) => x3.index !== -1);
      };
      fromRange = (range, filter3) => {
        const { startContainer, startOffset, endContainer, endOffset } = range;
        const start = nodeToParts(startContainer, startOffset, filter3);
        if (range.collapsed) return toString([start]);
        const end = nodeToParts(endContainer, endOffset, filter3);
        return buildRange([start], [end]);
      };
      toRange = (doc, parts, filter3) => {
        const startParts = collapse(parts);
        const endParts = collapse(parts, true);
        const root = doc.documentElement;
        const start = partsToNode(root, startParts[0], filter3);
        const end = partsToNode(root, endParts[0], filter3);
        const range = doc.createRange();
        if (start.before) range.setStartBefore(start.node);
        else if (start.after) range.setStartAfter(start.node);
        else range.setStart(start.node, start.offset);
        if (end.before) range.setEndBefore(end.node);
        else if (end.after) range.setEndAfter(end.node);
        else range.setEnd(end.node, end.offset);
        return range;
      };
      fromElements = (elements) => {
        const results = [];
        const { parentNode } = elements[0];
        const parts = nodeToParts(parentNode);
        for (const [index, node] of indexChildNodes(parentNode).entries()) {
          const el = elements[results.length];
          if (node === el)
            results.push(toString([parts.concat({ id: el.id, index })]));
        }
        return results;
      };
      toElement = (doc, parts) => partsToNode(doc.documentElement, collapse(parts)).node;
      fake = {
        fromIndex: (index) => wrap(`/6/${(index + 1) * 2}`),
        toIndex: (parts) => parts?.at(-1).index / 2 - 1
      };
    }
  });

  // vendor/zip.js
  var zip_exports = {};
  __export(zip_exports, {
    BlobReader: () => se,
    BlobWriter: () => Se,
    TextWriter: () => Ze,
    ZipReader: () => me,
    configure: () => Ce
  });
  function ye() {
    return vt;
  }
  function at(t2) {
    return Math.max(t2.chunkSize, Bn);
  }
  function Ce(t2) {
    let { baseURI: e2, chunkSize: n2, maxWorkers: r2, terminateWorkerTimeout: s2, useCompressionStream: a2, useWebWorkers: i2, CompressionStream: E2, DecompressionStream: o2, CompressionStreamZlib: f2, DecompressionStreamZlib: T2, workerURI: c, wasmURI: _ } = t2;
    h("baseURI", e2), h("wasmURI", _), h("workerURI", c), h("chunkSize", n2), h("maxWorkers", r2), h("terminateWorkerTimeout", s2), h("useCompressionStream", a2), h("useWebWorkers", i2), h("CompressionStream", E2), h("DecompressionStream", o2), h("CompressionStreamZlib", f2), h("DecompressionStreamZlib", T2);
  }
  function h(t2, e2) {
    e2 !== d && (vt[t2] = e2);
  }
  function Kt(t2, e2, n2) {
    e2 = x(e2, new TransformStream({ flush: n2 })), Object.defineProperty(t2, "readable", { get() {
      return e2;
    } });
  }
  function jt(t2, e2, n2, r2, s2, a2) {
    let i2 = e2 && r2 ? r2 : s2 || a2, E2 = n2.deflate64 ? Zn : Vn;
    try {
      t2 = x(t2, new i2(E2, n2));
    } catch (o2) {
      if (e2) if (s2) t2 = x(t2, new s2(E2, n2));
      else if (a2) t2 = x(t2, new a2(E2, n2));
      else throw o2;
      else throw o2;
    }
    return t2;
  }
  function x(t2, e2) {
    return t2.pipeThrough(e2);
  }
  async function lt(t2, ...e2) {
    try {
      await t2(...e2);
    } catch {
    }
  }
  function rr(t2, e2) {
    return { run: () => vn(t2, e2) };
  }
  function kn(t2, e2) {
    let { baseURI: n2, chunkSize: r2 } = e2, { wasmURI: s2 } = e2;
    if (!t2.interface) {
      typeof s2 == J && (s2 = s2());
      let a2;
      try {
        a2 = ze(t2.workerURI, n2, t2);
      } catch {
        return Be = false, rr(t2, e2);
      }
      Object.assign(t2, { worker: a2, interface: { run: () => Wn(t2, { chunkSize: r2, wasmURI: s2, baseURI: n2 }) } });
    }
    return t2.interface;
  }
  async function vn({ options: t2, readable: e2, writable: n2, onTaskFinished: r2 }, s2) {
    let a2;
    try {
      if (!t2.useCompressionStream) try {
        await Xn(s2);
      } catch {
        t2.useCompressionStream = true;
      }
      a2 = new Ye(t2, s2), await e2.pipeThrough(a2).pipeTo(n2, { preventClose: true, preventAbort: true });
      let { signature: i2, inputSize: E2, outputSize: o2 } = a2;
      return { signature: i2, inputSize: E2, outputSize: o2 };
    } catch (i2) {
      throw a2 && (i2.outputSize = a2.outputSize), i2;
    } finally {
      r2();
    }
  }
  async function Wn(t2, e2) {
    let n2, r2, s2 = new Promise((c, _) => {
      n2 = c, r2 = _;
    });
    Object.assign(t2, { reader: null, writer: null, resolveResult: n2, rejectResult: r2, result: s2 });
    let { readable: a2, options: i2 } = t2, { writable: E2, closed: o2 } = Kn(t2.writable), f2 = Ve({ type: Jt, options: i2, config: e2, readable: a2, writable: E2 }, t2);
    f2 || Object.assign(t2, { reader: a2.getReader(), writer: E2.getWriter() });
    let T2 = await s2;
    return f2 || await E2.getWriter().close(), await o2, T2;
  }
  function Kn(t2) {
    let { writable: e2, readable: n2 } = new TransformStream(), r2 = n2.pipeTo(t2, { preventClose: true });
    return { writable: e2, closed: r2 };
  }
  function ze(t2, e2, n2, r2, s2 = true) {
    let a2, i2, E2;
    if (_t === d) {
      let o2 = typeof t2 == J;
      o2 ? i2 = t2(s2) : i2 = t2;
      let f2 = i2.startsWith("data:"), T2 = i2.startsWith("blob:");
      if (f2 || T2) {
        r2 === d && (r2 = false), r2 && (E2 = er);
        try {
          a2 = new Worker(i2, E2);
        } catch (c) {
          if (T2) try {
            URL.revokeObjectURL(i2);
          } catch {
          }
          if (o2 && T2) return ze(t2, e2, n2, r2, false);
          if (r2) throw c;
          return ze(t2, e2, n2, true, false);
        }
      } else {
        r2 === d && (r2 = true), r2 && (E2 = er);
        try {
          i2 = new URL(i2, e2);
        } catch {
        }
        try {
          a2 = new Worker(i2, E2);
        } catch (c) {
          if (r2) throw c;
          return ze(t2, e2, n2, false, s2);
        }
      }
      _t = i2, tr = E2;
    } else a2 = new Worker(_t, tr);
    return a2.addEventListener(qt, (o2) => jn(o2, n2)), a2;
  }
  function Ve(t2, { worker: e2, writer: n2, onTaskFinished: r2, transferStreams: s2 }) {
    try {
      let { value: a2, readable: i2, writable: E2 } = t2, o2 = [];
      if (a2 && (t2.value = a2, o2.push(t2.value.buffer)), s2 && Tt ? (i2 && o2.push(i2), E2 && o2.push(E2)) : t2.readable = t2.writable = null, o2.length) try {
        return e2.postMessage(t2, o2), true;
      } catch {
        Tt = false, t2.readable = t2.writable = null, e2.postMessage(t2);
      }
      else e2.postMessage(t2);
    } catch (a2) {
      throw n2 && n2.releaseLock(), r2(), a2;
    }
  }
  async function jn({ data: t2 }, e2) {
    let { type: n2, value: r2, messageId: s2, result: a2, error: i2 } = t2, { reader: E2, writer: o2, resolveResult: f2, rejectResult: T2, onTaskFinished: c } = e2;
    try {
      if (i2) {
        let { message: R, stack: l2, code: u, name: S, outputSize: D2 } = i2, I = new Error(R);
        Object.assign(I, { stack: l2, code: u, name: S, outputSize: D2 }), _(I);
      } else {
        if (n2 == Qt) {
          let { value: R, done: l2 } = await E2.read();
          Ve({ type: ot, value: R, done: l2, messageId: s2 }, e2);
        }
        n2 == ot && (await o2.ready, await o2.write(new Uint8Array(r2)), Ve({ type: $t, messageId: s2 }, e2)), n2 == Et && _(null, a2);
      }
    } catch (R) {
      Ve({ type: Et, messageId: s2 }, e2), _(R);
    }
    function _(R, l2) {
      R ? T2(R) : f2(l2), o2 && o2.releaseLock(), c();
    }
  }
  async function At(t2, e2) {
    let { options: n2, config: r2 } = e2, { transferStreams: s2, useWebWorkers: a2, useCompressionStream: i2, compressed: E2, signed: o2, encrypted: f2 } = n2, { workerURI: T2, maxWorkers: c } = r2;
    e2.transferStreams = s2 || s2 === d;
    let _ = !E2 && !o2 && !f2 && !e2.transferStreams;
    return e2.useWebWorkers = !_ && (a2 || a2 === d && r2.useWebWorkers), e2.workerURI = e2.useWebWorkers && T2 ? T2 : d, n2.useCompressionStream = i2 || i2 === d && r2.useCompressionStream, (await R()).run();
    async function R() {
      let u = K.find((S) => !S.busy);
      if (u) return sr(u), new ne(u, t2, e2, l2);
      if (K.length < c) {
        let S = { indexWorker: nr };
        return nr++, K.push(S), new ne(S, t2, e2, l2);
      } else return new Promise((S) => Rt.push({ resolve: S, stream: t2, workerOptions: e2 }));
    }
    function l2(u) {
      if (Rt.length) {
        let [{ resolve: S, stream: D2, workerOptions: I }] = Rt.splice(0, 1);
        S(new ne(u, D2, I, l2));
      } else u.worker ? (sr(u), qn(u, e2)) : K = K.filter((S) => S != u);
    }
  }
  function qn(t2, e2) {
    let { config: n2 } = e2, { terminateWorkerTimeout: r2 } = n2;
    Number.isFinite(r2) && r2 >= 0 && (t2.terminated ? t2.terminated = false : t2.terminateTimeout = setTimeout(async () => {
      K = K.filter((s2) => s2 != t2);
      try {
        await t2.terminate();
      } catch {
      }
    }, r2));
  }
  function sr(t2) {
    let { terminateTimeout: e2 } = t2;
    e2 && (clearTimeout(e2), t2.terminateTimeout = null);
  }
  async function ie(t2, e2) {
    if (t2.init && !t2.initialized) await t2.init(e2);
    else return Promise.resolve();
  }
  function w(t2, e2, n2, r2) {
    return t2.readUint8Array(e2, n2, r2);
  }
  function or(t2) {
    if (es) {
      let e2 = "";
      for (let n2 = 0; n2 < t2.length; n2++) e2 += ar[t2[n2]];
      return e2;
    } else return new TextDecoder().decode(t2);
  }
  function Pe(t2, e2) {
    return e2 && e2.trim().toLowerCase() == "cp437" ? or(t2) : new TextDecoder(e2).decode(t2);
  }
  function Ln(t2, e2, n2) {
    let r2 = t2.rawBitFlag = m(e2, n2 + 2), s2 = (r2 & 1) == 1, a2 = O(e2, n2 + 6);
    Object.assign(t2, { encrypted: s2, version: m(e2, n2), bitFlag: { level: (r2 & 6) >> 1, dataDescriptor: (r2 & 8) == 8, languageEncodingFlag: (r2 & 2048) == 2048 }, rawLastModDate: a2, lastModDate: Fs(a2), filenameLength: m(e2, n2 + 22), extraFieldLength: m(e2, n2 + 24) });
  }
  function hn(t2, e2, n2, r2, s2) {
    let { rawExtraField: a2 } = e2, i2 = e2.extraField = /* @__PURE__ */ new Map(), E2 = N(new Uint8Array(a2)), o2 = 0;
    try {
      for (; o2 < a2.length; ) {
        let I = m(E2, o2), P = m(E2, o2 + 2);
        i2.set(I, { type: I, data: a2.slice(o2 + 4, o2 + 4 + P) }), o2 += 4 + P;
      }
    } catch {
    }
    let f2 = m(n2, r2 + 4);
    Object.assign(e2, { signature: O(n2, r2 + 10), compressedSize: O(n2, r2 + 14), uncompressedSize: O(n2, r2 + 18) });
    let T2 = i2.get(1);
    T2 && (Os(T2, e2), e2.extraFieldZip64 = T2);
    let c = i2.get(28789);
    c && (Br(c, dt, ut, e2, t2), e2.extraFieldUnicodePath = c);
    let _ = i2.get(25461);
    _ && (Br(_, ke, It, e2, t2), e2.extraFieldUnicodeComment = _);
    let R = i2.get(39169);
    R ? (Ns(R, e2, f2), e2.extraFieldAES = R) : e2.compressionMethod = f2;
    let l2 = i2.get(10);
    l2 && (Ds(l2, e2), e2.extraFieldNTFS = l2);
    let u = i2.get(30805);
    if (u) zr(u, e2, false), e2.extraFieldUnix = u;
    else {
      let I = i2.get(30837);
      I && (zr(I, e2, true), e2.extraFieldInfoZip = I);
    }
    let S = i2.get(21589);
    S && (Ps(S, e2, s2), e2.extraFieldExtendedTimestamp = S);
    let D2 = i2.get(6534);
    D2 && (e2.extraFieldUSDZ = D2);
  }
  function Os(t2, e2) {
    e2.zip64 = true;
    let n2 = N(t2.data), r2 = Is.filter(([s2, a2]) => e2[s2] == a2);
    for (let s2 = 0, a2 = 0; s2 < r2.length; s2++) {
      let [i2, E2] = r2[s2];
      if (e2[i2] == E2) {
        let o2 = Ss[E2];
        e2[i2] = t2[i2] = o2.getValue(n2, a2), a2 += o2.bytes;
      } else if (t2[i2]) throw new Error(mn);
    }
  }
  function Br(t2, e2, n2, r2, s2) {
    let a2 = N(t2.data), i2 = new Q();
    i2.append(s2[n2]);
    let E2 = N(new Uint8Array(4));
    E2.setUint32(0, i2.get(), true);
    let o2 = O(a2, 1);
    Object.assign(t2, { version: k(a2, 0), [e2]: Pe(t2.data.subarray(5)), valid: !s2.bitFlag.languageEncodingFlag && o2 == O(E2, 0) }), t2.valid && (r2[e2] = t2[e2], r2[e2 + us] = true);
  }
  function Ns(t2, e2, n2) {
    let r2 = N(t2.data), s2 = k(r2, 4);
    Object.assign(t2, { vendorVersion: k(r2, 0), vendorId: k(r2, 2), strength: s2, originalCompressionMethod: n2, compressionMethod: m(r2, 5) }), e2.compressionMethod = t2.compressionMethod;
  }
  function Ds(t2, e2) {
    let n2 = N(t2.data), r2 = 4, s2;
    try {
      for (; r2 < t2.data.length && !s2; ) {
        let a2 = m(n2, r2), i2 = m(n2, r2 + 2);
        a2 == 1 && (s2 = t2.data.slice(r2 + 4, r2 + 4 + i2)), r2 += 4 + i2;
      }
    } catch {
    }
    try {
      if (s2 && s2.length == 24) {
        let a2 = N(s2), i2 = a2.getBigUint64(0, true), E2 = a2.getBigUint64(8, true), o2 = a2.getBigUint64(16, true);
        Object.assign(t2, { rawLastModDate: i2, rawLastAccessDate: E2, rawCreationDate: o2 });
        let f2 = Mt(i2), T2 = Mt(E2), c = Mt(o2), _ = { lastModDate: f2, lastAccessDate: T2, creationDate: c };
        Object.assign(t2, _), Object.assign(e2, _);
      }
    } catch {
    }
  }
  function zr(t2, e2, n2) {
    try {
      let r2 = N(new Uint8Array(t2.data)), s2 = 0, a2 = k(r2, s2++), i2 = k(r2, s2++), E2 = t2.data.subarray(s2, s2 + i2);
      s2 += i2;
      let o2 = Vr(E2), f2 = k(r2, s2++), T2 = t2.data.subarray(s2, s2 + f2);
      s2 += f2;
      let c = Vr(T2), _ = d;
      if (!n2 && s2 + 2 <= t2.data.length) {
        let R = t2.data;
        _ = new DataView(R.buffer, R.byteOffset + s2, 2).getUint16(0, true);
      }
      Object.assign(t2, { version: a2, uid: o2, gid: c, unixMode: _ }), o2 !== d && (e2.uid = o2), c !== d && (e2.gid = c), _ !== d && (e2.unixMode = _);
    } catch {
    }
  }
  function Vr(t2) {
    let e2 = new Uint8Array(4);
    return e2.set(t2, 0), new DataView(e2.buffer, e2.byteOffset, 4).getUint32(0, true);
  }
  function Ps(t2, e2, n2) {
    let r2 = N(t2.data), s2 = k(r2, 0), a2 = [], i2 = [];
    n2 ? ((s2 & 1) == 1 && (a2.push(we), i2.push(We)), (s2 & 2) == 2 && (a2.push(Ke), i2.push(Er)), (s2 & 4) == 4 && (a2.push(je), i2.push(Dt))) : t2.data.length >= 5 && (a2.push(we), i2.push(We));
    let E2 = 1;
    a2.forEach((o2, f2) => {
      if (t2.data.length >= E2 + 4) {
        let T2 = O(r2, E2);
        e2[o2] = t2[o2] = new Date(T2 * 1e3);
        let c = i2[f2];
        t2[c] = T2;
      }
      E2 += 4;
    });
  }
  async function ws({ reader: t2, fileEntry: e2, offset: n2, diskNumberStart: r2, signature: s2, compressedSize: a2, uncompressedSize: i2, dataOffset: E2, dataDescriptor: o2, extraFieldZip64: f2, readRanges: T2 }) {
    let c = 0;
    if (r2) for (let l2 = 0; l2 < r2; l2++) {
      let u = t2.readers[l2];
      c += u.size;
    }
    let _ = 0;
    if (o2 && (f2 ? _ = 20 : _ = 12), _) {
      let l2 = await w(t2, E2 + a2, _ + 4, r2);
      if (O(N(l2), 0) == 134695760) {
        let S = O(N(l2), 4), D2, I;
        f2 ? (D2 = oe(N(l2), 8), I = oe(N(l2), 16)) : (D2 = O(N(l2), 8), I = O(N(l2), 12)), (e2.encrypted && !e2.zipCrypto || S == s2) && D2 == a2 && I == i2 && (_ += 4);
      }
    }
    let R = { start: c + n2, end: c + E2 + a2 + _, fileEntry: e2 };
    for (let l2 of T2) if (l2.fileEntry != e2 && R.start >= l2.start && R.start < l2.end) {
      let u = new Error(pn);
      throw u.overlappingEntry = l2.fileEntry, u;
    }
    T2.push(R);
  }
  async function ms(t2, e2, n2, r2, s2) {
    let a2 = new Uint8Array(4), i2 = N(a2);
    gs(i2, 0, e2);
    let E2 = r2 + s2;
    return await o2(r2) || await o2(Math.min(E2, n2));
    async function o2(f2) {
      let T2 = n2 - f2, c = await w(t2, T2, f2);
      for (let _ = c.length - r2; _ >= 0; _--) if (c[_] == a2[0] && c[_ + 1] == a2[1] && c[_ + 2] == a2[2] && c[_ + 3] == a2[3]) return { offset: T2 + _, buffer: c.slice(_, _ + r2).buffer };
    }
  }
  function F(t2, e2, n2) {
    return e2[n2] === d ? t2.options[n2] : e2[n2];
  }
  function Fs(t2) {
    let e2 = (t2 & 4294901760) >> 16, n2 = t2 & 65535;
    try {
      return new Date(1980 + ((e2 & 65024) >> 9), ((e2 & 480) >> 5) - 1, e2 & 31, (n2 & 63488) >> 11, (n2 & 2016) >> 5, (n2 & 31) * 2, 0);
    } catch {
    }
  }
  function Mt(t2) {
    return new Date(Number(t2 / BigInt(1e4) - BigInt(116444736e5)));
  }
  function k(t2, e2) {
    return t2.getUint8(e2);
  }
  function m(t2, e2) {
    return t2.getUint16(e2, true);
  }
  function O(t2, e2) {
    return t2.getUint32(e2, true);
  }
  function oe(t2, e2) {
    return Number(t2.getBigUint64(e2, true));
  }
  function gs(t2, e2, n2) {
    t2.setUint32(e2, n2, true);
  }
  function N(t2) {
    return new DataView(t2.buffer);
  }
  var import_meta, Hn, Gn, d, Me, W, J, Bn, kt, zn, vt, Wt, Q, Ae, $, ee, te, de, re, Vn, Zn, Ue, xe, qt, Jt, Qt, ot, $t, Et, ct, Ge, Ye, He, er, Be, _t, tr, Tt, Xn, ne, ft, K, Rt, nr, Jn, Qn, $n, ei, ir, ue, Ie, se, Se, Ze, Xe, Oe, Ne, De, ar, es, dt, ut, ke, It, ve, St, Ot, Nt, we, We, Ke, Er, je, Dt, cr, _r, lr, Tr, fr, Rr, Ar, dr, ur, Ir, Sr, Or, Nr, Dr, Pr, ts, rs, wr, mr, Fr, gr, ns, ss, is, as, os, Es, cs, _s, ls, Ts, fs, ae, pr, Lr, hr, Mr, yr, Pt, wt, mt, Ft, Cr, Ur, xr, br, gt, pt, Lt, ht, tt, Nn, Dn, Pn, wn, mn, Fn, gn, Gt, Bt, pn, Hr, us, Gr, Is, Ss, me, zt, ea;
  var init_zip = __esm({
    "vendor/zip.js"() {
      import_meta = {};
      Hn = new Date(2107, 11, 31);
      Gn = new Date(1980, 0, 1);
      d = void 0;
      Me = 1 / 0;
      W = "undefined";
      J = "function";
      Bn = 64;
      kt = 2;
      try {
        typeof navigator != W && navigator.hardwareConcurrency && (kt = navigator.hardwareConcurrency);
      } catch {
      }
      zn = { workerURI: "./core/web-worker-wasm.js", wasmURI: "./core/streams/zlib-wasm/zlib-streams.wasm", chunkSize: 64 * 1024, maxWorkers: kt, terminateWorkerTimeout: 5e3, useWebWorkers: true, useCompressionStream: true, CompressionStream: typeof CompressionStream != W && CompressionStream, DecompressionStream: typeof DecompressionStream != W && DecompressionStream };
      vt = Object.assign({}, zn);
      Wt = [];
      for (let t2 = 0; t2 < 256; t2++) {
        let e2 = t2;
        for (let n2 = 0; n2 < 8; n2++) e2 & 1 ? e2 = e2 >>> 1 ^ 3988292384 : e2 = e2 >>> 1;
        Wt[t2] = e2;
      }
      Q = class {
        constructor(e2) {
          this.crc = e2 || -1;
        }
        append(e2) {
          let n2 = this.crc | 0;
          for (let r2 = 0, s2 = e2.length | 0; r2 < s2; r2++) n2 = n2 >>> 8 ^ Wt[(n2 ^ e2[r2]) & 255];
          this.crc = n2;
        }
        get() {
          return ~this.crc;
        }
      };
      Ae = class extends TransformStream {
        constructor() {
          let e2, n2 = new Q();
          super({ transform(r2, s2) {
            n2.append(r2), s2.enqueue(r2);
          }, flush() {
            let r2 = new Uint8Array(4);
            new DataView(r2.buffer).setUint32(0, n2.get()), e2.value = r2;
          } }), e2 = this;
        }
      };
      $ = class {
        constructor() {
          throw new Error("Encrypted ZIP entries are unsupported");
        }
      };
      ee = class {
        constructor() {
          throw new Error("Encrypted ZIP entries are unsupported");
        }
      };
      te = "Invalid signature";
      de = "zipjs-abort-check-password";
      re = "Invalid uncompressed size";
      Vn = "deflate-raw";
      Zn = "deflate64-raw";
      Ue = class extends TransformStream {
        constructor(e2, { chunkSize: n2, CompressionStreamZlib: r2, CompressionStream: s2 }) {
          super({});
          let { compressed: a2, encrypted: i2, useCompressionStream: E2, zipCrypto: o2, signed: f2, level: T2 } = e2, c = this, _, R, l2 = super.readable;
          (!i2 || o2) && f2 && (_ = new Ae(), l2 = x(l2, _)), a2 && (l2 = jt(l2, E2, { level: T2, chunkSize: n2 }, s2, r2, s2)), i2 && (o2 ? l2 = x(l2, new ee(e2)) : (R = new $(e2), l2 = x(l2, R))), Kt(c, l2, () => {
            let u;
            i2 && !o2 && (u = R.signature), (!i2 || o2) && f2 && (u = new DataView(_.value.buffer).getUint32(0)), c.signature = u;
          });
        }
      };
      xe = class extends TransformStream {
        constructor(e2, { chunkSize: n2, DecompressionStreamZlib: r2, DecompressionStream: s2 }) {
          super({});
          let { zipCrypto: a2, encrypted: i2, signed: E2, signature: o2, compressed: f2, useCompressionStream: T2, deflate64: c } = e2, _, R, l2 = super.readable;
          i2 && (a2 ? l2 = x(l2, new ee(e2)) : (R = new $(e2), l2 = x(l2, R))), f2 && (l2 = jt(l2, T2, { chunkSize: n2, deflate64: c }, s2, r2, s2)), (!i2 || a2) && E2 && (_ = new Ae(), l2 = x(l2, _)), Kt(this, l2, () => {
            if ((!i2 || a2) && E2) {
              let u = new DataView(_.value.buffer);
              if (o2 != u.getUint32(0, false)) throw new Error(te);
            }
          });
        }
      };
      qt = "message";
      Jt = "start";
      Qt = "pull";
      ot = "data";
      $t = "ack";
      Et = "close";
      ct = "deflate";
      Ge = "inflate";
      Ye = class extends TransformStream {
        constructor(e2, n2) {
          super({});
          let r2 = this, { codecType: s2 } = e2, a2;
          s2.startsWith(ct) ? a2 = Ue : s2.startsWith(Ge) && (a2 = xe), r2.outputSize = 0;
          let i2 = 0, E2 = new a2(e2, n2), o2 = super.readable, f2 = new TransformStream({ transform(c, _) {
            c && c.length && (i2 += c.length, _.enqueue(c));
          }, flush() {
            Object.assign(r2, { inputSize: i2 });
          } }), T2 = new TransformStream({ transform(c, _) {
            if (c && c.length && (_.enqueue(c), r2.outputSize += c.length, e2.outputSize !== d && r2.outputSize > e2.outputSize)) throw new Error(re);
          }, flush() {
            let { signature: c } = E2;
            Object.assign(r2, { signature: c, inputSize: i2 });
          } });
          Object.defineProperty(r2, "readable", { get() {
            return o2.pipeThrough(f2).pipeThrough(E2).pipeThrough(T2);
          } });
        }
      };
      He = class extends TransformStream {
        constructor(e2) {
          let n2;
          super({ transform: r2, flush(s2) {
            n2 && n2.length && s2.enqueue(n2);
          } });
          function r2(s2, a2) {
            if (n2) {
              let i2 = new Uint8Array(n2.length + s2.length);
              i2.set(n2), i2.set(s2, n2.length), s2 = i2, n2 = null;
            }
            s2.length > e2 ? (a2.enqueue(s2.slice(0, e2)), r2(s2.slice(e2), a2)) : n2 = s2;
          }
        }
      };
      er = { type: "module" };
      Tt = true;
      try {
        Tt = typeof structuredClone == J && structuredClone(new DOMException("", "AbortError")).code !== d;
      } catch {
      }
      Xn = () => {
      };
      ne = class {
        constructor(e2, { readable: n2, writable: r2 }, { options: s2, config: a2, streamOptions: i2, useWebWorkers: E2, transferStreams: o2, workerURI: f2 }, T2) {
          let { signal: c } = i2;
          return Object.assign(e2, { busy: true, readable: n2.pipeThrough(new He(a2.chunkSize)).pipeThrough(new ft(i2), { signal: c }), writable: r2, options: Object.assign({}, s2), workerURI: f2, transferStreams: o2, terminate() {
            return new Promise((_) => {
              let { worker: R, busy: l2 } = e2;
              R ? (l2 ? e2.resolveTerminated = _ : (R.terminate(), _()), e2.interface = null) : _();
            });
          }, onTaskFinished() {
            let { resolveTerminated: _ } = e2;
            _ && (e2.resolveTerminated = null, e2.terminated = true, e2.worker.terminate(), _()), e2.busy = false, T2(e2);
          } }), Be === d && (Be = typeof Worker != W), (E2 && Be ? kn : rr)(e2, a2);
        }
      };
      ft = class extends TransformStream {
        constructor({ onstart: e2, onprogress: n2, size: r2, onend: s2 }) {
          let a2 = 0;
          super({ async start() {
            e2 && await lt(e2, r2);
          }, async transform(i2, E2) {
            a2 += i2.length, n2 && await lt(n2, a2, r2), E2.enqueue(i2);
          }, async flush() {
            s2 && await lt(s2, a2);
          } });
        }
      };
      K = [];
      Rt = [];
      nr = 0;
      Jn = "Writer iterator completed too soon";
      Qn = "Content-Type";
      $n = 64 * 1024;
      ei = 256 * 1024;
      ir = "writable";
      ue = class {
        constructor() {
          this.size = 0;
        }
        init() {
          this.initialized = true;
        }
      };
      Ie = class extends ue {
        get readable() {
          let e2 = this, { chunkSize: n2 = $n } = e2, r2 = new ReadableStream({ start() {
            this.chunkOffset = 0;
          }, async pull(s2) {
            let { offset: a2 = 0, size: i2, diskNumberStart: E2 } = r2, { chunkOffset: o2 } = this, f2 = i2 === d ? n2 : Math.min(n2, i2 - o2), T2 = await w(e2, a2 + o2, f2, E2);
            s2.enqueue(T2), o2 + n2 > i2 || i2 === d && !T2.length && f2 ? s2.close() : this.chunkOffset += n2;
          } });
          return r2;
        }
      };
      se = class extends Ie {
        constructor(e2) {
          super(), Object.assign(this, { blob: e2, size: e2.size });
        }
        async readUint8Array(e2, n2) {
          let r2 = this, s2 = e2 + n2, i2 = await (e2 || s2 < r2.size ? r2.blob.slice(e2, s2) : r2.blob).arrayBuffer();
          return i2.byteLength > n2 && (i2 = i2.slice(e2, s2)), new Uint8Array(i2);
        }
      };
      Se = class extends ue {
        constructor(e2) {
          super();
          let n2 = this, r2 = new TransformStream(), s2 = [];
          e2 && s2.push([Qn, e2]), Object.defineProperty(n2, ir, { get() {
            return r2.writable;
          } }), n2.blob = new Response(r2.readable, { headers: s2 }).blob();
        }
        getData() {
          return this.blob;
        }
      };
      Ze = class extends Se {
        constructor(e2) {
          super(e2), Object.assign(this, { encoding: e2, utf8: !e2 || e2.toLowerCase() == "utf-8" });
        }
        async getData() {
          let { encoding: e2, utf8: n2 } = this, r2 = await super.getData();
          if (r2.text && n2) return r2.text();
          {
            let s2 = new FileReader();
            return new Promise((a2, i2) => {
              Object.assign(s2, { onload: ({ target: E2 }) => a2(E2.result), onerror: () => i2(s2.error) }), s2.readAsText(r2, e2);
            });
          }
        }
      };
      Xe = class extends Ie {
        constructor(e2) {
          super(), this.readers = e2;
        }
        async init() {
          let e2 = this, { readers: n2 } = e2;
          e2.lastDiskNumber = 0, e2.lastDiskOffset = 0, await Promise.all(n2.map(async (r2, s2) => {
            await r2.init(), s2 != n2.length - 1 && (e2.lastDiskOffset += r2.size), e2.size += r2.size;
          })), super.init();
        }
        async readUint8Array(e2, n2, r2 = 0) {
          let s2 = this, { readers: a2 } = this, i2, E2 = r2;
          E2 == -1 && (E2 = a2.length - 1);
          let o2 = e2;
          for (; a2[E2] && o2 >= a2[E2].size; ) o2 -= a2[E2].size, E2++;
          let f2 = a2[E2];
          if (f2) {
            let T2 = f2.size;
            if (o2 + n2 <= T2) i2 = await w(f2, o2, n2);
            else {
              let c = T2 - o2;
              i2 = new Uint8Array(n2);
              let _ = await w(f2, o2, c);
              i2.set(_, 0);
              let R = await s2.readUint8Array(e2 + c, n2 - c, r2);
              i2.set(R, c), _.length + R.length < n2 && (i2 = i2.subarray(0, _.length + R.length));
            }
          } else i2 = new Uint8Array();
          return s2.lastDiskNumber = Math.max(E2, s2.lastDiskNumber), i2;
        }
      };
      Oe = class extends ue {
        constructor(e2, n2 = 4294967295) {
          super();
          let r2 = this;
          Object.assign(r2, { diskNumber: 0, diskOffset: 0, size: 0, maxSize: n2, availableSize: n2 });
          let s2, a2, i2, E2 = new WritableStream({ async write(T2) {
            let { availableSize: c } = r2;
            if (i2) T2.length >= c ? (await o2(T2.subarray(0, c)), await f2(), r2.diskOffset += s2.size, r2.diskNumber++, i2 = null, await this.write(T2.subarray(c))) : await o2(T2);
            else {
              let { value: _, done: R } = await e2.next();
              if (R && !_) throw new Error(Jn);
              s2 = _, s2.size = 0, s2.maxSize && (r2.maxSize = s2.maxSize), r2.availableSize = r2.maxSize, await ie(s2), a2 = _.writable, i2 = a2.getWriter(), await this.write(T2);
            }
          }, async close() {
            await i2.ready, await f2();
          } });
          Object.defineProperty(r2, ir, { get() {
            return E2;
          } });
          async function o2(T2) {
            let c = T2.length;
            c && (await i2.ready, await i2.write(T2), s2.size += c, r2.size += c, r2.availableSize -= c);
          }
          async function f2() {
            await i2.close();
          }
        }
      };
      Ne = class {
        constructor(e2) {
          return Array.isArray(e2) && (e2 = new Xe(e2)), e2 instanceof ReadableStream && (e2 = { readable: e2 }), e2;
        }
      };
      De = class {
        constructor(e2) {
          return e2.writable === d && typeof e2.next == J && (e2 = new Oe(e2)), e2 instanceof WritableStream && (e2 = { writable: e2 }), e2.size === d && (e2.size = 0), e2 instanceof Oe || Object.assign(e2, { diskNumber: 0, diskOffset: 0, availableSize: Me, maxSize: Me }), e2;
        }
      };
      ar = "\0\u263A\u263B\u2665\u2666\u2663\u2660\u2022\u25D8\u25CB\u25D9\u2642\u2640\u266A\u266B\u263C\u25BA\u25C4\u2195\u203C\xB6\xA7\u25AC\u21A8\u2191\u2193\u2192\u2190\u221F\u2194\u25B2\u25BC !\"#$%&'()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\\]^_`abcdefghijklmnopqrstuvwxyz{|}~\u2302\xC7\xFC\xE9\xE2\xE4\xE0\xE5\xE7\xEA\xEB\xE8\xEF\xEE\xEC\xC4\xC5\xC9\xE6\xC6\xF4\xF6\xF2\xFB\xF9\xFF\xD6\xDC\xA2\xA3\xA5\u20A7\u0192\xE1\xED\xF3\xFA\xF1\xD1\xAA\xBA\xBF\u2310\xAC\xBD\xBC\xA1\xAB\xBB\u2591\u2592\u2593\u2502\u2524\u2561\u2562\u2556\u2555\u2563\u2551\u2557\u255D\u255C\u255B\u2510\u2514\u2534\u252C\u251C\u2500\u253C\u255E\u255F\u255A\u2554\u2569\u2566\u2560\u2550\u256C\u2567\u2568\u2564\u2565\u2559\u2558\u2552\u2553\u256B\u256A\u2518\u250C\u2588\u2584\u258C\u2590\u2580\u03B1\xDF\u0393\u03C0\u03A3\u03C3\xB5\u03C4\u03A6\u0398\u03A9\u03B4\u221E\u03C6\u03B5\u2229\u2261\xB1\u2265\u2264\u2320\u2321\xF7\u2248\xB0\u2219\xB7\u221A\u207F\xB2\u25A0 ".split("");
      es = ar.length == 256;
      dt = "filename";
      ut = "rawFilename";
      ke = "comment";
      It = "rawComment";
      ve = "uncompressedSize";
      St = "compressedSize";
      Ot = "offset";
      Nt = "diskNumberStart";
      we = "lastModDate";
      We = "rawLastModDate";
      Ke = "lastAccessDate";
      Er = "rawLastAccessDate";
      je = "creationDate";
      Dt = "rawCreationDate";
      cr = "internalFileAttributes";
      _r = "externalFileAttributes";
      lr = "msdosAttributesRaw";
      Tr = "msdosAttributes";
      fr = "msDosCompatible";
      Rr = "zip64";
      Ar = "encrypted";
      dr = "version";
      ur = "versionMadeBy";
      Ir = "zipCrypto";
      Sr = "directory";
      Or = "executable";
      Nr = "compressionMethod";
      Dr = "signature";
      Pr = "extraField";
      ts = "extraFieldInfoZip";
      rs = "extraFieldUnix";
      wr = "unixMode";
      mr = "setuid";
      Fr = "setgid";
      gr = "sticky";
      ns = "bitFlag";
      ss = "filenameUTF8";
      is = "commentUTF8";
      as = "rawExtraField";
      os = "extraFieldZip64";
      Es = "extraFieldUnicodePath";
      cs = "extraFieldUnicodeComment";
      _s = "extraFieldAES";
      ls = "extraFieldNTFS";
      Ts = "extraFieldExtendedTimestamp";
      fs = [dt, ut, ve, St, we, We, ke, It, Ke, je, Dt, Ot, Nt, cr, _r, lr, Tr, fr, Rr, Ar, dr, ur, Ir, Sr, Or, Nr, Dr, Pr, rs, ts, "uid", "gid", wr, mr, Fr, gr, ns, ss, is, as, os, Es, cs, _s, ls, Ts];
      ae = class {
        constructor(e2) {
          fs.forEach((n2) => this[n2] = e2[n2]);
        }
      };
      pr = "filenameEncoding";
      Lr = "commentEncoding";
      hr = "decodeText";
      Mr = "extractPrependedData";
      yr = "extractAppendedData";
      Pt = "password";
      wt = "rawPassword";
      mt = "passThrough";
      Ft = "signal";
      Cr = "checkPasswordOnly";
      Ur = "checkOverlappingEntryOnly";
      xr = "checkOverlappingEntry";
      br = "checkSignature";
      gt = "useWebWorkers";
      pt = "useCompressionStream";
      Lt = "transferStreams";
      ht = "preventClose";
      tt = "File format is not recognized";
      Nn = "End of central directory not found";
      Dn = "End of Zip64 central directory locator not found";
      Pn = "Central directory header not found";
      wn = "Local file header not found";
      mn = "Zip64 extra field not found";
      Fn = "File contains encrypted entry";
      gn = "Encryption method not supported";
      Gt = "Compression method not supported";
      Bt = "Split zip file";
      pn = "Overlapping entry found";
      Hr = "utf-8";
      us = "UTF8";
      Gr = "cp437";
      Is = [[ve, 4294967295], [St, 4294967295], [Ot, 4294967295], [Nt, 65535]];
      Ss = { 65535: { getValue: O, bytes: 4 }, 4294967295: { getValue: oe, bytes: 8 } };
      me = class {
        constructor(e2, n2 = {}) {
          Object.assign(this, { reader: new Ne(e2), options: n2, config: ye(), readRanges: [] });
        }
        async *getEntriesGenerator(e2 = {}) {
          let n2 = this, { reader: r2 } = n2, { config: s2 } = n2;
          if (await ie(r2), (r2.size === d || !r2.readUint8Array) && (r2 = new se(await new Response(r2.readable).blob()), await ie(r2)), r2.size < 22) throw new Error(tt);
          r2.chunkSize = at(s2);
          let a2 = await ms(r2, 101010256, r2.size, 22, 65535 * 16);
          if (!a2) {
            let p2 = await w(r2, 0, 4), A2 = N(p2);
            throw O(A2) == 134695760 ? new Error(Bt) : new Error(Nn);
          }
          let i2 = N(a2), E2 = O(i2, 12), o2 = O(i2, 16), f2 = a2.offset, T2 = m(i2, 20), c = f2 + 22 + T2, _ = m(i2, 4), R = r2.lastDiskNumber || 0, l2 = m(i2, 6), u = m(i2, 8), S = 0, D2 = 0;
          if (o2 == 4294967295 || E2 == 4294967295 || u == 65535 || l2 == 65535) {
            let p2 = await w(r2, a2.offset - 20, 20), A2 = N(p2);
            if (O(A2, 0) == 117853008) {
              o2 = oe(A2, 8);
              let z2 = await w(r2, o2, 56, -1), L = N(z2), y2 = a2.offset - 20 - 56;
              if (O(L, 0) != 101075792 && o2 != y2) {
                let b2 = o2;
                o2 = y2, o2 > b2 && (S = o2 - b2), z2 = await w(r2, o2, 56, -1), L = N(z2);
              }
              if (O(L, 0) != 101075792) throw new Error(Dn);
              _ == 65535 && (_ = O(L, 16)), l2 == 65535 && (l2 = O(L, 20)), u == 65535 && (u = oe(L, 32)), E2 == 4294967295 && (E2 = oe(L, 40)), o2 -= E2;
            }
          }
          if (o2 >= r2.size && (S = r2.size - o2 - E2 - 22, o2 = r2.size - E2 - 22), R != _) throw new Error(Bt);
          if (o2 < 0) throw new Error(tt);
          let I = 0, P = await w(r2, o2, E2, l2), g2 = N(P);
          if (E2) {
            let p2 = a2.offset - E2;
            if (O(g2, I) != 33639248 && o2 != p2) {
              let A2 = o2;
              o2 = p2, o2 > A2 && (S += o2 - A2), P = await w(r2, o2, E2, l2), g2 = N(P);
            }
          }
          let v2 = a2.offset - o2 - (r2.lastDiskOffset || 0);
          if (E2 != v2 && v2 >= 0 && (E2 = v2, P = await w(r2, o2, E2, l2), g2 = N(P)), o2 < 0 || o2 >= r2.size) throw new Error(tt);
          let G = F(n2, e2, pr), B = F(n2, e2, Lr);
          for (let p2 = 0; p2 < u; p2++) {
            let A2 = new zt(r2, s2, n2.options);
            if (O(g2, I) != 33639248) throw new Error(Pn);
            Ln(A2, g2, I + 6);
            let z2 = !!A2.bitFlag.languageEncodingFlag, L = I + 46, y2 = L + A2.filenameLength, b2 = y2 + A2.extraFieldLength, j = m(g2, I + 4), ce = j >> 8 == 0, nt = j >> 8 == 3, V = P.subarray(L, y2), _e = m(g2, I + 32), q = b2 + _e, le = P.subarray(b2, q), Fe = z2, ge = z2, Te = O(g2, I + 38), Y = Te & 255, pe = { readOnly: !!(Y & 1), hidden: !!(Y & 2), system: !!(Y & 4), directory: !!(Y & 16), archive: !!(Y & 32) }, H = O(g2, I + 42) + S, C = F(n2, e2, hr) || Pe, Vt = Fe ? Hr : G || Gr, Zt = ge ? Hr : B || Gr, Le = C(V, Vt);
            Le === d && (Le = Pe(V, Vt));
            let st = C(le, Zt);
            st === d && (st = Pe(le, Zt)), Object.assign(A2, { versionMadeBy: j, msDosCompatible: ce, compressedSize: 0, uncompressedSize: 0, commentLength: _e, offset: H, diskNumberStart: m(g2, I + 34), internalFileAttributes: m(g2, I + 36), externalFileAttributes: Te, msdosAttributesRaw: Y, msdosAttributes: pe, rawFilename: V, filenameUTF8: Fe, commentUTF8: ge, rawExtraField: P.subarray(y2, b2), rawComment: le, filename: Le, comment: st }), D2 = Math.max(H, D2), hn(A2, A2, g2, I + 6);
            let fe = A2.externalFileAttributes >> 16 & 65535;
            A2.unixMode === d && (fe & 16877) != 0 && (A2.unixMode = fe);
            let Mn = !!(A2.unixMode & 2048), yn = !!(A2.unixMode & 1024), Cn = !!(A2.unixMode & 512), Un = A2.unixMode !== d ? (A2.unixMode & 73) != 0 : nt && (fe & 73) != 0, xn = A2.unixMode !== d && (A2.unixMode & 61440) == 16384, bn = (fe & 61440) == 16384;
            Object.assign(A2, { setuid: Mn, setgid: yn, sticky: Cn, unixExternalUpper: fe, internalFileAttribute: A2.internalFileAttributes, externalFileAttribute: A2.externalFileAttributes, executable: Un, directory: xn || bn || ce && pe.directory || Le.endsWith("/") && !A2.uncompressedSize, zipCrypto: A2.encrypted && !A2.extraFieldAES });
            let Re = new ae(A2);
            Re.getData = (it, he) => A2.getData(it, Re, n2.readRanges, he), Re.arrayBuffer = async (it) => {
              let he = new TransformStream(), [Yn] = await Promise.all([new Response(he.readable).arrayBuffer(), A2.getData(he, Re, n2.readRanges, it)]);
              return Yn;
            }, I = q;
            let { onprogress: Xt } = e2;
            if (Xt) try {
              await Xt(p2 + 1, u, new ae(A2));
            } catch {
            }
            yield Re;
          }
          let M = F(n2, e2, Mr), Ee = F(n2, e2, yr);
          return M && (n2.prependedData = D2 > 0 ? await w(r2, 0, D2) : new Uint8Array()), n2.comment = T2 ? await w(r2, f2 + 22, T2) : new Uint8Array(), Ee && (n2.appendedData = c < r2.size ? await w(r2, c, r2.size - c) : new Uint8Array()), true;
        }
        async getEntries(e2 = {}) {
          let n2 = [];
          for await (let r2 of this.getEntriesGenerator(e2)) n2.push(r2);
          return n2;
        }
        async close() {
        }
      };
      zt = class {
        constructor(e2, n2, r2) {
          Object.assign(this, { reader: e2, config: n2, options: r2 });
        }
        async getData(e2, n2, r2, s2 = {}) {
          let a2 = this, { reader: i2, offset: E2, diskNumberStart: o2, extraFieldAES: f2, extraFieldZip64: T2, compressionMethod: c, config: _, bitFlag: R, signature: l2, rawLastModDate: u, uncompressedSize: S, compressedSize: D2 } = a2, { dataDescriptor: I } = R, P = n2.localDirectory = {}, g2 = await w(i2, E2, 30, o2), v2 = N(g2), G = F(a2, s2, Pt), B = F(a2, s2, wt), M = F(a2, s2, mt);
          if (G = G && G.length && G, B = B && B.length && B, f2 && f2.originalCompressionMethod != 99) throw new Error(Gt);
          if (c != 0 && c != 8 && c != 9 && !M) throw new Error(Gt);
          if (O(v2, 0) != 67324752) throw new Error(wn);
          Ln(P, v2, 4);
          let { extraFieldLength: Ee, filenameLength: p2, lastAccessDate: A2, creationDate: z2 } = P;
          P.rawExtraField = Ee ? await w(i2, E2 + 30 + p2, Ee, o2) : new Uint8Array(), hn(a2, P, v2, 4, true), Object.assign(n2, { lastAccessDate: A2, creationDate: z2 });
          let L = a2.encrypted && P.encrypted && !M, y2 = L && !f2;
          if (M || (n2.zipCrypto = y2), L) {
            if (!y2 && f2.strength === d) throw new Error(gn);
            if (!G && !B) throw new Error(Fn);
          }
          let b2 = E2 + 30 + p2 + Ee, j = D2, ce = i2.readable;
          Object.assign(ce, { diskNumberStart: o2, offset: b2, size: j });
          let nt = F(a2, s2, Ft), V = F(a2, s2, Cr), _e = F(a2, s2, xr), q = F(a2, s2, Ur);
          q && (_e = true);
          let { onstart: le, onprogress: Fe, onend: ge } = s2, Te = c == 9, Y = F(a2, s2, pt);
          Te && (Y = false);
          let pe = { options: { codecType: Ge, password: G, rawPassword: B, zipCrypto: y2, encryptionStrength: f2 && f2.strength, signed: F(a2, s2, br) && !M, passwordVerification: y2 && (I ? u >>> 8 & 255 : l2 >>> 24 & 255), outputSize: M ? D2 : S, signature: l2, compressed: c != 0 && !M, encrypted: a2.encrypted && !M, useWebWorkers: F(a2, s2, gt), useCompressionStream: Y, transferStreams: F(a2, s2, Lt), deflate64: Te, checkPasswordOnly: V }, config: _, streamOptions: { signal: nt, size: j, onstart: le, onprogress: Fe, onend: ge } };
          _e && await ws({ reader: i2, fileEntry: n2, offset: E2, diskNumberStart: o2, signature: l2, compressedSize: D2, uncompressedSize: S, dataOffset: b2, dataDescriptor: I || P.bitFlag.dataDescriptor, extraFieldZip64: T2 || P.extraFieldZip64, readRanges: r2 });
          let H;
          try {
            if (!q) {
              V && (e2 = new WritableStream()), e2 = new De(e2), await ie(e2, M ? D2 : S), { writable: H } = e2;
              let { outputSize: C } = await At({ readable: ce, writable: H }, pe);
              if (e2.size += C, C != (M ? D2 : S)) throw new Error(re);
            }
          } catch (C) {
            if (C.outputSize !== d && (e2.size += C.outputSize), !V || C.message != de) throw C;
          } finally {
            !F(a2, s2, ht) && H && !H.locked && await H.getWriter().close();
          }
          return V || q ? d : e2.getData ? e2.getData() : H;
        }
      };
      ea = new Uint8Array([7, 0, 2, 0, 65, 69, 3, 0, 0]);
      try {
        Ce({ baseURI: import_meta.url });
      } catch {
      }
    }
  });

  // epub.js
  var epub_exports = {};
  __export(epub_exports, {
    EPUB: () => EPUB
  });
  var NS, MIME, PREFIX, RELATORS, ONIX5, camel, normalizeWhitespace, filterAttribute, getAttributes, getElementText, childGetter, resolveURL, isExternal, pathRelative, pathDirname, replaceSeries, regexEscape, tidy, getPrefixes, getPropertyURL, getMetadata, parseNav, parseNCX, parseClock, MediaOverlay, isUUID, getUUID, getIdentifier, deobfuscate, WebCryptoSHA1, deobfuscators, Encryption, Resources, Loader, getHTMLFragment, getPageSpread, getDisplayOptions, EPUB;
  var init_epub = __esm({
    "epub.js"() {
      init_epubcfi();
      NS = {
        CONTAINER: "urn:oasis:names:tc:opendocument:xmlns:container",
        XHTML: "http://www.w3.org/1999/xhtml",
        OPF: "http://www.idpf.org/2007/opf",
        EPUB: "http://www.idpf.org/2007/ops",
        DC: "http://purl.org/dc/elements/1.1/",
        DCTERMS: "http://purl.org/dc/terms/",
        ENC: "http://www.w3.org/2001/04/xmlenc#",
        NCX: "http://www.daisy.org/z3986/2005/ncx/",
        XLINK: "http://www.w3.org/1999/xlink",
        SMIL: "http://www.w3.org/ns/SMIL"
      };
      MIME = {
        XML: "application/xml",
        NCX: "application/x-dtbncx+xml",
        XHTML: "application/xhtml+xml",
        HTML: "text/html",
        CSS: "text/css",
        SVG: "image/svg+xml",
        JS: /\/(x-)?(javascript|ecmascript)/
      };
      PREFIX = {
        a11y: "http://www.idpf.org/epub/vocab/package/a11y/#",
        dcterms: "http://purl.org/dc/terms/",
        marc: "http://id.loc.gov/vocabulary/",
        media: "http://www.idpf.org/epub/vocab/overlays/#",
        onix: "http://www.editeur.org/ONIX/book/codelists/current.html#",
        rendition: "http://www.idpf.org/vocab/rendition/#",
        schema: "http://schema.org/",
        xsd: "http://www.w3.org/2001/XMLSchema#",
        msv: "http://www.idpf.org/epub/vocab/structure/magazine/#",
        prism: "http://www.prismstandard.org/specifications/3.0/PRISM_CV_Spec_3.0.htm#"
      };
      RELATORS = {
        art: "artist",
        aut: "author",
        clr: "colorist",
        edt: "editor",
        ill: "illustrator",
        nrt: "narrator",
        trl: "translator",
        pbl: "publisher"
      };
      ONIX5 = {
        "02": "isbn",
        "06": "doi",
        "15": "isbn",
        "26": "doi",
        "34": "issn"
      };
      camel = (x3) => x3.toLowerCase().replace(/[-:](.)/g, (_, g2) => g2.toUpperCase());
      normalizeWhitespace = (str) => str ? str.replace(/[\t\n\f\r ]+/g, " ").replace(/^[\t\n\f\r ]+/, "").replace(/[\t\n\f\r ]+$/, "") : "";
      filterAttribute = (attr, value, isList) => isList ? (el) => el.getAttribute(attr)?.split(/\s/)?.includes(value) : typeof value === "function" ? (el) => value(el.getAttribute(attr)) : (el) => el.getAttribute(attr) === value;
      getAttributes = (...xs) => (el) => el ? Object.fromEntries(xs.map((x3) => [camel(x3), el.getAttribute(x3)])) : null;
      getElementText = (el) => normalizeWhitespace(el?.textContent);
      childGetter = (doc, ns2) => {
        const useNS = doc.lookupNamespaceURI(null) === ns2 || doc.lookupPrefix(ns2);
        const f2 = useNS ? (el, name) => (el2) => el2.namespaceURI === ns2 && el2.localName === name : (el, name) => (el2) => el2.localName === name;
        return {
          $: (el, name) => [...el.children].find(f2(el, name)),
          $$: (el, name) => [...el.children].filter(f2(el, name)),
          $$$: useNS ? (el, name) => [...el.getElementsByTagNameNS(ns2, name)] : (el, name) => [...el.getElementsByTagName(name)]
        };
      };
      resolveURL = (url, relativeTo) => {
        try {
          if (relativeTo.includes(":")) return new URL(url, relativeTo);
          const root = "https://invalid.invalid/";
          const obj = new URL(url, root + relativeTo);
          obj.search = "";
          return decodeURI(obj.href.replace(root, ""));
        } catch (e2) {
          console.warn(e2);
          return url;
        }
      };
      isExternal = (uri) => /^(?!blob)\w+:/i.test(uri);
      pathRelative = (from, to) => {
        if (!from) return to;
        const as2 = from.replace(/\/$/, "").split("/");
        const bs = to.replace(/\/$/, "").split("/");
        const i2 = (as2.length > bs.length ? as2 : bs).findIndex((_, i3) => as2[i3] !== bs[i3]);
        return i2 < 0 ? "" : Array(as2.length - i2).fill("..").concat(bs.slice(i2)).join("/");
      };
      pathDirname = (str) => str.slice(0, str.lastIndexOf("/") + 1);
      replaceSeries = async (str, regex, f2) => {
        const matches = [];
        str.replace(regex, (...args) => (matches.push(args), null));
        const results = [];
        for (const args of matches) results.push(await f2(...args));
        return str.replace(regex, () => results.shift());
      };
      regexEscape = (str) => str.replace(/[-/\\^$*+?.()|[\]{}]/g, "\\$&");
      tidy = (obj) => {
        for (const [key, val] of Object.entries(obj))
          if (val == null) delete obj[key];
          else if (Array.isArray(val)) {
            obj[key] = val.filter((x3) => x3).map((x3) => typeof x3 === "object" && !Array.isArray(x3) ? tidy(x3) : x3);
            if (!obj[key].length) delete obj[key];
            else if (obj[key].length === 1) obj[key] = obj[key][0];
          } else if (typeof val === "object") {
            obj[key] = tidy(val);
            if (!Object.keys(val).length) delete obj[key];
          }
        const keys = Object.keys(obj);
        if (keys.length === 1 && keys[0] === "name") return obj[keys[0]];
        return obj;
      };
      getPrefixes = (doc) => {
        const map = new Map(Object.entries(PREFIX));
        const value = doc.documentElement.getAttributeNS(NS.EPUB, "prefix") || doc.documentElement.getAttribute("prefix");
        if (value) for (const [, prefix, url] of value.matchAll(/(.+): +(.+)[ \t\r\n]*/g)) map.set(prefix, url);
        return map;
      };
      getPropertyURL = (value, prefixes) => {
        if (!value) return null;
        const [a2, b2] = value.split(":");
        const prefix = b2 ? a2 : null;
        const reference = b2 ? b2 : a2;
        const baseURL = prefixes.get(prefix);
        return baseURL ? baseURL + reference : null;
      };
      getMetadata = (opf) => {
        const { $: $2 } = childGetter(opf, NS.OPF);
        const $metadata = $2(opf.documentElement, "metadata");
        const els = Object.groupBy($metadata.children, (el) => el.namespaceURI === NS.DC ? "dc" : el.namespaceURI === NS.OPF && el.localName === "meta" ? el.hasAttribute("name") ? "legacyMeta" : "meta" : "");
        const baseLang = $metadata.getAttribute("xml:lang") ?? opf.documentElement.getAttribute("xml:lang") ?? "und";
        const prefixes = getPrefixes(opf);
        const parse2 = (el) => {
          const property = el.getAttribute("property");
          const scheme = el.getAttribute("scheme");
          return {
            property: getPropertyURL(property, prefixes) ?? property,
            scheme: getPropertyURL(scheme, prefixes) ?? scheme,
            lang: el.getAttribute("xml:lang"),
            value: getElementText(el),
            props: getProperties(el),
            // `opf:` attributes from EPUB 2 & EPUB 3.1 (removed in EPUB 3.2)
            attrs: Object.fromEntries(Array.from(el.attributes).filter((attr) => attr.namespaceURI === NS.OPF).map((attr) => [attr.localName, attr.value]))
          };
        };
        const refines = Map.groupBy(els.meta ?? [], (el) => el.getAttribute("refines"));
        const getProperties = (el) => {
          const els2 = refines.get(el ? "#" + el.getAttribute("id") : null);
          if (!els2) return null;
          return Object.groupBy(els2.map(parse2), (x3) => x3.property);
        };
        const dc = Object.fromEntries(Object.entries(Object.groupBy(els.dc, (el) => el.localName)).map(([name, els2]) => [name, els2.map(parse2)]));
        const properties = getProperties() ?? {};
        const legacyMeta = Object.fromEntries(els.legacyMeta?.map((el) => [el.getAttribute("name"), el.getAttribute("content")]) ?? []);
        const one = (x3) => x3?.[0]?.value;
        const prop = (x3, p2) => one(x3?.props?.[p2]);
        const makeLanguageMap = (x3) => {
          if (!x3) return null;
          const alts = x3.props?.["alternate-script"] ?? [];
          const altRep = x3.attrs["alt-rep"];
          if (!alts.length && (!x3.lang || x3.lang === baseLang) && !altRep) return x3.value;
          const map = { [x3.lang ?? baseLang]: x3.value };
          if (altRep) map[x3.attrs["alt-rep-lang"]] = altRep;
          for (const y2 of alts) map[y2.lang] ??= y2.value;
          return map;
        };
        const makeContributor = (x3) => x3 ? {
          name: makeLanguageMap(x3),
          sortAs: makeLanguageMap(x3.props?.["file-as"]?.[0]) ?? x3.attrs["file-as"],
          role: x3.props?.role?.filter((x4) => x4.scheme === PREFIX.marc + "relators")?.map((x4) => x4.value) ?? [x3.attrs.role],
          code: prop(x3, "term") ?? x3.attrs.term,
          scheme: prop(x3, "authority") ?? x3.attrs.authority
        } : null;
        const makeCollection = (x3) => ({
          name: makeLanguageMap(x3),
          // NOTE: webpub requires number but EPUB allows values like "2.2.1"
          position: one(x3.props?.["group-position"])
        });
        const makeAltIdentifier = (x3) => {
          const { value } = x3;
          if (/^urn:/i.test(value)) return value;
          if (/^doi:/i.test(value)) return `urn:${value}`;
          const type = x3.props?.["identifier-type"];
          if (!type) {
            const scheme = x3.attrs.scheme;
            if (!scheme) return value;
            if (/^(doi|isbn|uuid)$/i.test(scheme)) return `urn:${scheme}:${value}`;
            return { scheme, value };
          }
          if (type.scheme === PREFIX.onix + "codelist5") {
            const nid = ONIX5[type.value];
            if (nid) return `urn:${nid}:${value}`;
          }
          return value;
        };
        const belongsTo = Object.groupBy(
          properties["belongs-to-collection"] ?? [],
          (x3) => prop(x3, "collection-type") === "series" ? "series" : "collection"
        );
        const mainTitle = dc.title?.find((x3) => prop(x3, "title-type") === "main") ?? dc.title?.[0];
        const metadata = {
          identifier: getIdentifier(opf),
          title: makeLanguageMap(mainTitle),
          sortAs: makeLanguageMap(mainTitle?.props?.["file-as"]?.[0]) ?? mainTitle?.attrs?.["file-as"] ?? legacyMeta?.["calibre:title_sort"],
          subtitle: dc.title?.find((x3) => prop(x3, "title-type") === "subtitle")?.value,
          language: dc.language?.map((x3) => x3.value),
          description: one(dc.description),
          publisher: dc.publisher?.map(makeContributor),
          published: dc.date?.find((x3) => x3.attrs.event === "publication")?.value ?? one(dc.date),
          modified: one(properties[PREFIX.dcterms + "modified"]) ?? dc.date?.find((x3) => x3.attrs.event === "modification")?.value,
          subject: dc.subject?.map(makeContributor),
          belongsTo: {
            collection: belongsTo.collection?.map(makeCollection),
            series: belongsTo.series?.map(makeCollection) ?? legacyMeta?.["calibre:series"] ? {
              name: legacyMeta?.["calibre:series"],
              position: parseFloat(legacyMeta?.["calibre:series_index"])
            } : null
          },
          altIdentifier: dc.identifier?.map(makeAltIdentifier),
          source: dc.source?.map(makeAltIdentifier),
          // NOTE: not in webpub schema
          rights: one(dc.rights),
          // NOTE: not in webpub schema
          pageBreakSource: one(properties["pageBreakSource"])
          // NOTE: not in webpub schema
        };
        const remapContributor = (defaultKey) => (x3) => {
          const keys = new Set(x3.role?.map((role) => RELATORS[role] ?? defaultKey));
          return [keys.size ? keys : [defaultKey], x3];
        };
        for (const [keys, val] of [].concat(
          dc.creator?.map(makeContributor)?.map(remapContributor("author")) ?? [],
          dc.contributor?.map(makeContributor)?.map(remapContributor("contributor")) ?? []
        ))
          for (const key of keys)
            if (metadata[key]) metadata[key].push(val);
            else metadata[key] = [val];
        tidy(metadata);
        if (metadata.altIdentifier === metadata.identifier)
          delete metadata.altIdentifier;
        const rendition = {};
        const media = {};
        for (const [key, val] of Object.entries(properties)) {
          if (key.startsWith(PREFIX.rendition))
            rendition[camel(key.replace(PREFIX.rendition, ""))] = one(val);
          else if (key.startsWith(PREFIX.media))
            media[camel(key.replace(PREFIX.media, ""))] = one(val);
        }
        if (media.duration) media.duration = parseClock(media.duration);
        return { metadata, rendition, media };
      };
      parseNav = (doc, resolve = (f2) => f2) => {
        const { $: $2, $$, $$$ } = childGetter(doc, NS.XHTML);
        const resolveHref = (href) => href ? decodeURI(resolve(href)) : null;
        const parseLI = (getType) => ($li) => {
          const $a = $2($li, "a") ?? $2($li, "span");
          const $ol = $2($li, "ol");
          const href = resolveHref($a?.getAttribute("href"));
          const label = getElementText($a) || $a?.getAttribute("title");
          const result = { label, href, subitems: parseOL($ol) };
          if (getType) result.type = $a?.getAttributeNS(NS.EPUB, "type")?.split(/\s/);
          return result;
        };
        const parseOL = ($ol, getType) => $ol ? $$($ol, "li").map(parseLI(getType)) : null;
        const parseNav2 = ($nav, getType) => parseOL($2($nav, "ol"), getType);
        const $$nav = $$$(doc, "nav");
        let toc = null, pageList = null, landmarks = null, others = [];
        for (const $nav of $$nav) {
          const type = $nav.getAttributeNS(NS.EPUB, "type")?.split(/\s/) ?? [];
          if (type.includes("toc")) toc ??= parseNav2($nav);
          else if (type.includes("page-list")) pageList ??= parseNav2($nav);
          else if (type.includes("landmarks")) landmarks ??= parseNav2($nav, true);
          else others.push({
            label: getElementText($nav.firstElementChild),
            type,
            list: parseNav2($nav)
          });
        }
        return { toc, pageList, landmarks, others };
      };
      parseNCX = (doc, resolve = (f2) => f2) => {
        const { $: $2, $$ } = childGetter(doc, NS.NCX);
        const resolveHref = (href) => href ? decodeURI(resolve(href)) : null;
        const parseItem = (el) => {
          const $label = $2(el, "navLabel");
          const $content = $2(el, "content");
          const label = getElementText($label);
          const href = resolveHref($content.getAttribute("src"));
          if (el.localName === "navPoint") {
            const els = $$(el, "navPoint");
            return { label, href, subitems: els.length ? els.map(parseItem) : null };
          }
          return { label, href };
        };
        const parseList = (el, itemName) => $$(el, itemName).map(parseItem);
        const getSingle = (container, itemName) => {
          const $container = $2(doc.documentElement, container);
          return $container ? parseList($container, itemName) : null;
        };
        return {
          toc: getSingle("navMap", "navPoint"),
          pageList: getSingle("pageList", "pageTarget"),
          others: $$(doc.documentElement, "navList").map((el) => ({
            label: getElementText($2(el, "navLabel")),
            list: parseList(el, "navTarget")
          }))
        };
      };
      parseClock = (str) => {
        if (!str) return;
        const parts = str.split(":").map((x4) => parseFloat(x4));
        if (parts.length === 3) {
          const [h3, m3, s2] = parts;
          return h3 * 60 * 60 + m3 * 60 + s2;
        }
        if (parts.length === 2) {
          const [m3, s2] = parts;
          return m3 * 60 + s2;
        }
        const [x3, unit] = str.split(/(?=[^\d.])/);
        const n2 = parseFloat(x3);
        const f2 = unit === "h" ? 60 * 60 : unit === "min" ? 60 : unit === "ms" ? 1e-3 : 1;
        return n2 * f2;
      };
      MediaOverlay = class extends EventTarget {
        #entries;
        #lastMediaOverlayItem;
        #sectionIndex;
        #audioIndex;
        #itemIndex;
        #audio;
        #volume = 1;
        #rate = 1;
        #state;
        constructor(book, loadXML) {
          super();
          this.book = book;
          this.loadXML = loadXML;
        }
        async #loadSMIL(item) {
          if (this.#lastMediaOverlayItem === item) return;
          const doc = await this.loadXML(item.href);
          const resolve = (href) => href ? resolveURL(href, item.href) : null;
          const { $: $2, $$$ } = childGetter(doc, NS.SMIL);
          this.#audioIndex = -1;
          this.#itemIndex = -1;
          this.#entries = $$$(doc, "par").reduce((arr, $par) => {
            const text = resolve($2($par, "text")?.getAttribute("src"));
            const $audio = $2($par, "audio");
            if (!text || !$audio) return arr;
            const src = resolve($audio.getAttribute("src"));
            const begin = parseClock($audio.getAttribute("clipBegin"));
            const end = parseClock($audio.getAttribute("clipEnd"));
            const last = arr.at(-1);
            if (last?.src === src) last.items.push({ text, begin, end });
            else arr.push({ src, items: [{ text, begin, end }] });
            return arr;
          }, []);
          this.#lastMediaOverlayItem = item;
        }
        get #activeAudio() {
          return this.#entries[this.#audioIndex];
        }
        get #activeItem() {
          return this.#activeAudio?.items?.[this.#itemIndex];
        }
        #error(e2) {
          console.error(e2);
          this.dispatchEvent(new CustomEvent("error", { detail: e2 }));
        }
        #highlight() {
          this.dispatchEvent(new CustomEvent("highlight", { detail: this.#activeItem }));
        }
        #unhighlight() {
          this.dispatchEvent(new CustomEvent("unhighlight", { detail: this.#activeItem }));
        }
        async #play(audioIndex, itemIndex) {
          this.#stop();
          this.#audioIndex = audioIndex;
          this.#itemIndex = itemIndex;
          const src = this.#activeAudio?.src;
          if (!src || !this.#activeItem) return this.start(this.#sectionIndex + 1);
          const url = URL.createObjectURL(await this.book.loadBlob(src));
          const audio = new Audio(url);
          this.#audio = audio;
          audio.volume = this.#volume;
          audio.playbackRate = this.#rate;
          audio.addEventListener("timeupdate", () => {
            if (audio.paused) return;
            const t2 = audio.currentTime;
            const { items } = this.#activeAudio;
            if (t2 > this.#activeItem?.end) {
              this.#unhighlight();
              if (this.#itemIndex === items.length - 1) {
                this.#play(this.#audioIndex + 1, 0).catch((e2) => this.#error(e2));
                return;
              }
            }
            const oldIndex = this.#itemIndex;
            while (items[this.#itemIndex + 1]?.begin <= t2) this.#itemIndex++;
            if (this.#itemIndex !== oldIndex) this.#highlight();
          });
          audio.addEventListener("error", () => this.#error(new Error(`Failed to load ${src}`)));
          audio.addEventListener("playing", () => this.#highlight());
          audio.addEventListener("ended", () => {
            this.#unhighlight();
            URL.revokeObjectURL(url);
            this.#audio = null;
            this.#play(audioIndex + 1, 0).catch((e2) => this.#error(e2));
          });
          if (this.#state === "paused") {
            this.#highlight();
            audio.currentTime = this.#activeItem.begin ?? 0;
          } else audio.addEventListener("canplaythrough", () => {
            audio.currentTime = this.#activeItem.begin ?? 0;
            this.#state = "playing";
            audio.play().catch((e2) => this.#error(e2));
          }, { once: true });
        }
        async start(sectionIndex, filter3 = () => true) {
          this.#audio?.pause();
          const section = this.book.sections[sectionIndex];
          const href = section?.id;
          if (!href) return;
          const { mediaOverlay } = section;
          if (!mediaOverlay) return this.start(sectionIndex + 1);
          this.#sectionIndex = sectionIndex;
          await this.#loadSMIL(mediaOverlay);
          for (let i2 = 0; i2 < this.#entries.length; i2++) {
            const { items } = this.#entries[i2];
            for (let j = 0; j < items.length; j++) {
              if (items[j].text.split("#")[0] === href && filter3(items[j], j, items))
                return this.#play(i2, j).catch((e2) => this.#error(e2));
            }
          }
        }
        pause() {
          this.#state = "paused";
          this.#audio?.pause();
        }
        resume() {
          this.#state = "playing";
          this.#audio?.play().catch((e2) => this.#error(e2));
        }
        #stop() {
          if (this.#audio) {
            this.#audio.pause();
            URL.revokeObjectURL(this.#audio.src);
            this.#audio = null;
            this.#unhighlight();
          }
        }
        stop() {
          this.#state = "stopped";
          this.#stop();
        }
        prev() {
          if (this.#itemIndex > 0) this.#play(this.#audioIndex, this.#itemIndex - 1);
          else if (this.#audioIndex > 0) this.#play(
            this.#audioIndex - 1,
            this.#entries[this.#audioIndex - 1].items.length - 1
          );
          else if (this.#sectionIndex > 0)
            this.start(this.#sectionIndex - 1, (_, i2, items) => i2 === items.length - 1);
        }
        next() {
          this.#play(this.#audioIndex, this.#itemIndex + 1);
        }
        setVolume(volume) {
          this.#volume = volume;
          if (this.#audio) this.#audio.volume = volume;
        }
        setRate(rate) {
          this.#rate = rate;
          if (this.#audio) this.#audio.playbackRate = rate;
        }
      };
      isUUID = /([0-9a-f]{8})-([0-9a-f]{4})-([0-9a-f]{4})-([0-9a-f]{4})-([0-9a-f]{12})/;
      getUUID = (opf) => {
        for (const el of opf.getElementsByTagNameNS(NS.DC, "identifier")) {
          const [id] = getElementText(el).split(":").slice(-1);
          if (isUUID.test(id)) return id;
        }
        return "";
      };
      getIdentifier = (opf) => getElementText(
        opf.getElementById(opf.documentElement.getAttribute("unique-identifier")) ?? opf.getElementsByTagNameNS(NS.DC, "identifier")[0]
      );
      deobfuscate = async (key, length, blob) => {
        const array = new Uint8Array(await blob.slice(0, length).arrayBuffer());
        length = Math.min(length, array.length);
        for (var i2 = 0; i2 < length; i2++) array[i2] = array[i2] ^ key[i2 % key.length];
        return new Blob([array, blob.slice(length)], { type: blob.type });
      };
      WebCryptoSHA1 = async (str) => {
        const data = new TextEncoder().encode(str);
        const buffer = await globalThis.crypto.subtle.digest("SHA-1", data);
        return new Uint8Array(buffer);
      };
      deobfuscators = (sha1 = WebCryptoSHA1) => ({
        "http://www.idpf.org/2008/embedding": {
          key: (opf) => sha1(getIdentifier(opf).replaceAll(/[\u0020\u0009\u000d\u000a]/g, "")),
          decode: (key, blob) => deobfuscate(key, 1040, blob)
        },
        "http://ns.adobe.com/pdf/enc#RC": {
          key: (opf) => {
            const uuid = getUUID(opf).replaceAll("-", "");
            return Uint8Array.from({ length: 16 }, (_, i2) => parseInt(uuid.slice(i2 * 2, i2 * 2 + 2), 16));
          },
          decode: (key, blob) => deobfuscate(key, 1024, blob)
        }
      });
      Encryption = class {
        #uris = /* @__PURE__ */ new Map();
        #decoders = /* @__PURE__ */ new Map();
        #algorithms;
        constructor(algorithms) {
          this.#algorithms = algorithms;
        }
        async init(encryption, opf) {
          if (!encryption) return;
          const data = Array.from(
            encryption.getElementsByTagNameNS(NS.ENC, "EncryptedData"),
            (el) => ({
              algorithm: el.getElementsByTagNameNS(NS.ENC, "EncryptionMethod")[0]?.getAttribute("Algorithm"),
              uri: el.getElementsByTagNameNS(NS.ENC, "CipherReference")[0]?.getAttribute("URI")
            })
          );
          for (const { algorithm, uri } of data) {
            if (!this.#decoders.has(algorithm)) {
              const algo = this.#algorithms[algorithm];
              if (!algo) {
                console.warn("Unknown encryption algorithm");
                continue;
              }
              const key = await algo.key(opf);
              this.#decoders.set(algorithm, (blob) => algo.decode(key, blob));
            }
            this.#uris.set(uri, algorithm);
          }
        }
        getDecoder(uri) {
          return this.#decoders.get(this.#uris.get(uri)) ?? ((x3) => x3);
        }
      };
      Resources = class {
        constructor({ opf, resolveHref }) {
          this.opf = opf;
          const { $: $2, $$, $$$ } = childGetter(opf, NS.OPF);
          const $manifest = $2(opf.documentElement, "manifest");
          const $spine = $2(opf.documentElement, "spine");
          const $$itemref = $$($spine, "itemref");
          this.manifest = $$($manifest, "item").map(getAttributes("href", "id", "media-type", "properties", "media-overlay")).map((item) => {
            item.href = resolveHref(item.href);
            item.properties = item.properties?.split(/\s/);
            return item;
          });
          this.manifestById = new Map(this.manifest.map((item) => [item.id, item]));
          this.spine = $$itemref.map(getAttributes("idref", "id", "linear", "properties")).map((item) => (item.properties = item.properties?.split(/\s/), item));
          this.pageProgressionDirection = $spine.getAttribute("page-progression-direction");
          this.navPath = this.getItemByProperty("nav")?.href;
          this.ncxPath = (this.getItemByID($spine.getAttribute("toc")) ?? this.manifest.find((item) => item.mediaType === MIME.NCX))?.href;
          const $guide = $2(opf.documentElement, "guide");
          if ($guide) this.guide = $$($guide, "reference").map(getAttributes("type", "title", "href")).map(({ type, title, href }) => ({
            label: title,
            type: type.split(/\s/),
            href: resolveHref(href)
          }));
          this.cover = this.getItemByProperty("cover-image") ?? this.getItemByID($$$(opf, "meta").find(filterAttribute("name", "cover"))?.getAttribute("content")) ?? this.getItemByHref(this.guide?.find((ref) => ref.type.includes("cover"))?.href);
          this.cfis = fromElements($$itemref);
        }
        getItemByID(id) {
          return this.manifestById.get(id);
        }
        getItemByHref(href) {
          return this.manifest.find((item) => item.href === href);
        }
        getItemByProperty(prop) {
          return this.manifest.find((item) => item.properties?.includes(prop));
        }
        resolveCFI(cfi) {
          const parts = parse(cfi);
          const top = (parts.parent ?? parts).shift();
          let $itemref = toElement(this.opf, top);
          if ($itemref && $itemref.nodeName !== "idref") {
            top.at(-1).id = null;
            $itemref = toElement(this.opf, top);
          }
          const idref = $itemref?.getAttribute("idref");
          const index = this.spine.findIndex((item) => item.idref === idref);
          const anchor = (doc) => toRange(doc, parts);
          return { index, anchor };
        }
      };
      Loader = class {
        #cache = /* @__PURE__ */ new Map();
        #children = /* @__PURE__ */ new Map();
        #refCount = /* @__PURE__ */ new Map();
        eventTarget = new EventTarget();
        constructor({ loadText, loadBlob, resources }) {
          this.loadText = loadText;
          this.loadBlob = loadBlob;
          this.manifest = resources.manifest;
          this.assets = resources.manifest;
        }
        async createURL(href, data, type, parent) {
          if (!data) return "";
          const detail = { data, type };
          Object.defineProperty(detail, "name", { value: href });
          const event = new CustomEvent("data", { detail });
          this.eventTarget.dispatchEvent(event);
          const newData = await event.detail.data;
          const newType = await event.detail.type;
          const url = URL.createObjectURL(new Blob([newData], { type: newType }));
          this.#cache.set(href, url);
          this.#refCount.set(href, 1);
          if (parent) {
            const childList = this.#children.get(parent);
            if (childList) childList.push(href);
            else this.#children.set(parent, [href]);
          }
          return url;
        }
        ref(href, parent) {
          const childList = this.#children.get(parent);
          if (!childList?.includes(href)) {
            this.#refCount.set(href, this.#refCount.get(href) + 1);
            if (childList) childList.push(href);
            else this.#children.set(parent, [href]);
          }
          return this.#cache.get(href);
        }
        unref(href) {
          if (!this.#refCount.has(href)) return;
          const count = this.#refCount.get(href) - 1;
          if (count < 1) {
            URL.revokeObjectURL(this.#cache.get(href));
            this.#cache.delete(href);
            this.#refCount.delete(href);
            const childList = this.#children.get(href);
            if (childList) while (childList.length) this.unref(childList.pop());
            this.#children.delete(href);
          } else this.#refCount.set(href, count);
        }
        // load manifest item, recursively loading all resources as needed
        async loadItem(item, parents = []) {
          if (!item) return null;
          const { href, mediaType } = item;
          const isScript = MIME.JS.test(item.mediaType);
          const detail = { type: mediaType, isScript, allow: true };
          const event = new CustomEvent("load", { detail });
          this.eventTarget.dispatchEvent(event);
          const allow = await event.detail.allow;
          if (!allow) return null;
          const parent = parents.at(-1);
          if (this.#cache.has(href)) return this.ref(href, parent);
          const shouldReplace = (isScript || [MIME.XHTML, MIME.HTML, MIME.CSS, MIME.SVG].includes(mediaType)) && parents.every((p2) => p2 !== href);
          if (shouldReplace) return this.loadReplaced(item, parents);
          const tryLoadBlob = Promise.resolve().then(() => this.loadBlob(href));
          return this.createURL(href, tryLoadBlob, mediaType, parent);
        }
        async loadHref(href, base, parents = []) {
          if (isExternal(href)) return href;
          const path = resolveURL(href, base);
          const item = this.manifest.find((item2) => item2.href === path);
          if (!item) return href;
          return this.loadItem(item, parents.concat(base));
        }
        async loadReplaced(item, parents = []) {
          const { href, mediaType } = item;
          const parent = parents.at(-1);
          let str = "";
          try {
            str = await this.loadText(href);
          } catch (e2) {
            return this.createURL(href, Promise.reject(e2), mediaType, parent);
          }
          if (!str) return null;
          if ([MIME.XHTML, MIME.HTML, MIME.SVG].includes(mediaType)) {
            let doc = new DOMParser().parseFromString(str, mediaType);
            if (mediaType === MIME.XHTML && (doc.querySelector("parsererror") || !doc.documentElement?.namespaceURI)) {
              console.warn(doc.querySelector("parsererror")?.innerText ?? "Invalid XHTML");
              item.mediaType = MIME.HTML;
              doc = new DOMParser().parseFromString(str, item.mediaType);
            }
            if ([MIME.XHTML, MIME.SVG].includes(item.mediaType)) {
              let child = doc.firstChild;
              while (child instanceof ProcessingInstruction) {
                if (child.data) {
                  const replacedData = await replaceSeries(
                    child.data,
                    /(?:^|\s*)(href\s*=\s*['"])([^'"]*)(['"])/i,
                    (_, p1, p2, p3) => this.loadHref(p2, href, parents).then((p22) => `${p1}${p22}${p3}`)
                  );
                  child.replaceWith(doc.createProcessingInstruction(
                    child.target,
                    replacedData
                  ));
                }
                child = child.nextSibling;
              }
            }
            const replace = async (el, attr) => el.setAttribute(
              attr,
              await this.loadHref(el.getAttribute(attr), href, parents)
            );
            for (const el of doc.querySelectorAll("link[href]")) await replace(el, "href");
            for (const el of doc.querySelectorAll("[src]")) await replace(el, "src");
            for (const el of doc.querySelectorAll("[poster]")) await replace(el, "poster");
            for (const el of doc.querySelectorAll("object[data]")) await replace(el, "data");
            for (const el of doc.querySelectorAll("[*|href]:not([href])"))
              el.setAttributeNS(NS.XLINK, "href", await this.loadHref(
                el.getAttributeNS(NS.XLINK, "href"),
                href,
                parents
              ));
            for (const el of doc.querySelectorAll("[srcset]"))
              el.setAttribute("srcset", await replaceSeries(
                el.getAttribute("srcset"),
                /(\s*)(.+?)\s*((?:\s[\d.]+[wx])+\s*(?:,|$)|,\s+|$)/g,
                (_, p1, p2, p3) => this.loadHref(p2, href, parents).then((p22) => `${p1}${p22}${p3}`)
              ));
            for (const el of doc.querySelectorAll("style"))
              if (el.textContent) el.textContent = await this.replaceCSS(el.textContent, href, parents);
            for (const el of doc.querySelectorAll("[style]"))
              el.setAttribute(
                "style",
                await this.replaceCSS(el.getAttribute("style"), href, parents)
              );
            const result2 = new XMLSerializer().serializeToString(doc);
            return this.createURL(href, result2, item.mediaType, parent);
          }
          const result = mediaType === MIME.CSS ? await this.replaceCSS(str, href, parents) : await this.replaceString(str, href, parents);
          return this.createURL(href, result, mediaType, parent);
        }
        async replaceCSS(str, href, parents = []) {
          const replacedUrls = await replaceSeries(
            str,
            /url\(\s*["']?([^'"\n]*?)\s*["']?\s*\)/gi,
            (_, url) => this.loadHref(url, href, parents).then((url2) => `url("${url2}")`)
          );
          return replaceSeries(
            replacedUrls,
            /@import\s*["']([^"'\n]*?)["']/gi,
            (_, url) => this.loadHref(url, href, parents).then((url2) => `@import "${url2}"`)
          );
        }
        // find & replace all possible relative paths for all assets without parsing
        replaceString(str, href, parents = []) {
          const assetMap = /* @__PURE__ */ new Map();
          const urls = this.assets.map((asset) => {
            if (asset.href === href) return;
            const relative = pathRelative(pathDirname(href), asset.href);
            const relativeEnc = encodeURI(relative);
            const rootRelative = "/" + asset.href;
            const rootRelativeEnc = encodeURI(rootRelative);
            const set = /* @__PURE__ */ new Set([relative, relativeEnc, rootRelative, rootRelativeEnc]);
            for (const url of set) assetMap.set(url, asset);
            return Array.from(set);
          }).flat().filter((x3) => x3);
          if (!urls.length) return str;
          const regex = new RegExp(urls.map(regexEscape).join("|"), "g");
          return replaceSeries(str, regex, async (match) => this.loadItem(
            assetMap.get(match.replace(/^\//, "")),
            parents.concat(href)
          ));
        }
        unloadItem(item) {
          this.unref(item?.href);
        }
        destroy() {
          for (const url of this.#cache.values()) URL.revokeObjectURL(url);
        }
      };
      getHTMLFragment = (doc, id) => doc.getElementById(id) ?? doc.querySelector(`[name="${CSS.escape(id)}"]`);
      getPageSpread = (properties) => {
        for (const p2 of properties) {
          if (p2 === "page-spread-left" || p2 === "rendition:page-spread-left")
            return "left";
          if (p2 === "page-spread-right" || p2 === "rendition:page-spread-right")
            return "right";
          if (p2 === "rendition:page-spread-center") return "center";
        }
      };
      getDisplayOptions = (doc) => {
        if (!doc) return null;
        return {
          fixedLayout: getElementText(doc.querySelector('option[name="fixed-layout"]')),
          openToSpread: getElementText(doc.querySelector('option[name="open-to-spread"]'))
        };
      };
      EPUB = class {
        parser = new DOMParser();
        #loader;
        #encryption;
        constructor({ loadText, loadBlob, getSize, sha1 }) {
          this.loadText = loadText;
          this.loadBlob = loadBlob;
          this.getSize = getSize;
          this.#encryption = new Encryption(deobfuscators(sha1));
        }
        async #loadXML(uri) {
          const str = await this.loadText(uri);
          if (!str) return null;
          const doc = this.parser.parseFromString(str, MIME.XML);
          if (doc.querySelector("parsererror"))
            throw new Error(`XML parsing error: ${uri}
${doc.querySelector("parsererror").innerText}`);
          return doc;
        }
        async init() {
          const $container = await this.#loadXML("META-INF/container.xml");
          if (!$container) throw new Error("Failed to load container file");
          const opfs = Array.from(
            $container.getElementsByTagNameNS(NS.CONTAINER, "rootfile"),
            getAttributes("full-path", "media-type")
          ).filter((file) => file.mediaType === "application/oebps-package+xml");
          if (!opfs.length) throw new Error("No package document defined in container");
          const opfPath = opfs[0].fullPath;
          const opf = await this.#loadXML(opfPath);
          if (!opf) throw new Error("Failed to load package document");
          const $encryption = await this.#loadXML("META-INF/encryption.xml");
          await this.#encryption.init($encryption, opf);
          this.resources = new Resources({
            opf,
            resolveHref: (url) => resolveURL(url, opfPath)
          });
          this.#loader = new Loader({
            loadText: this.loadText,
            loadBlob: (uri) => Promise.resolve(this.loadBlob(uri)).then(this.#encryption.getDecoder(uri)),
            resources: this.resources
          });
          this.transformTarget = this.#loader.eventTarget;
          this.sections = this.resources.spine.map((spineItem, index) => {
            const { idref, linear, properties = [] } = spineItem;
            const item = this.resources.getItemByID(idref);
            if (!item) {
              console.warn(`Could not find item with ID "${idref}" in manifest`);
              return null;
            }
            return {
              id: item.href,
              load: () => this.#loader.loadItem(item),
              unload: () => this.#loader.unloadItem(item),
              createDocument: () => this.loadDocument(item),
              size: this.getSize(item.href),
              cfi: this.resources.cfis[index],
              linear,
              pageSpread: getPageSpread(properties),
              resolveHref: (href) => resolveURL(href, item.href),
              mediaOverlay: item.mediaOverlay ? this.resources.getItemByID(item.mediaOverlay) : null
            };
          }).filter((s2) => s2);
          const { navPath, ncxPath } = this.resources;
          if (navPath) try {
            const resolve = (url) => resolveURL(url, navPath);
            const nav = parseNav(await this.#loadXML(navPath), resolve);
            this.toc = nav.toc;
            this.pageList = nav.pageList;
            this.landmarks = nav.landmarks;
          } catch (e2) {
            console.warn(e2);
          }
          if (!this.toc && ncxPath) try {
            const resolve = (url) => resolveURL(url, ncxPath);
            const ncx = parseNCX(await this.#loadXML(ncxPath), resolve);
            this.toc = ncx.toc;
            this.pageList = ncx.pageList;
          } catch (e2) {
            console.warn(e2);
          }
          this.landmarks ??= this.resources.guide;
          const { metadata, rendition, media } = getMetadata(opf);
          this.metadata = metadata;
          this.rendition = rendition;
          this.media = media;
          this.dir = this.resources.pageProgressionDirection;
          const displayOptions = getDisplayOptions(
            await this.#loadXML("META-INF/com.apple.ibooks.display-options.xml") ?? await this.#loadXML("META-INF/com.kobobooks.display-options.xml")
          );
          if (displayOptions) {
            if (displayOptions.fixedLayout === "true")
              this.rendition.layout ??= "pre-paginated";
            if (displayOptions.openToSpread === "false") this.sections.find((section) => section.linear !== "no").pageSpread ??= this.dir === "rtl" ? "left" : "right";
          }
          return this;
        }
        async loadDocument(item) {
          const str = await this.loadText(item.href);
          return this.parser.parseFromString(str, item.mediaType);
        }
        getMediaOverlay() {
          return new MediaOverlay(this, this.#loadXML.bind(this));
        }
        resolveCFI(cfi) {
          return this.resources.resolveCFI(cfi);
        }
        resolveHref(href) {
          const [path, hash] = href.split("#");
          const item = this.resources.getItemByHref(decodeURI(path));
          if (!item) return null;
          const index = this.resources.spine.findIndex(({ idref }) => idref === item.id);
          const anchor = hash ? (doc) => getHTMLFragment(doc, hash) : () => 0;
          return { index, anchor };
        }
        splitTOCHref(href) {
          return href?.split("#") ?? [];
        }
        getTOCFragment(doc, id) {
          return doc.getElementById(id) ?? doc.querySelector(`[name="${CSS.escape(id)}"]`);
        }
        isExternal(uri) {
          return isExternal(uri);
        }
        async getCover() {
          const cover = this.resources?.cover;
          return cover?.href ? new Blob([await this.loadBlob(cover.href)], { type: cover.mediaType }) : null;
        }
        async getCalibreBookmarks() {
          const txt = await this.loadText("META-INF/calibre_bookmarks.txt");
          const magic = "encoding=json+base64:";
          if (txt?.startsWith(magic)) {
            const json = atob(txt.slice(magic.length));
            return JSON.parse(json);
          }
        }
        destroy() {
          this.#loader?.destroy();
        }
      };
    }
  });

  // comic-book.js
  var comic_book_exports = {};
  __export(comic_book_exports, {
    makeComicBook: () => makeComicBook
  });
  var makeComicBook;
  var init_comic_book = __esm({
    "comic-book.js"() {
      makeComicBook = () => {
        throw new Error("not supported");
      };
    }
  });

  // fb2.js
  var fb2_exports = {};
  __export(fb2_exports, {
    makeFB2: () => makeFB2
  });
  var makeFB2;
  var init_fb2 = __esm({
    "fb2.js"() {
      makeFB2 = () => {
        throw new Error("not supported");
      };
    }
  });

  // pdf.js
  var pdf_exports = {};
  __export(pdf_exports, {
    makePDF: () => makePDF
  });
  var makePDF;
  var init_pdf = __esm({
    "pdf.js"() {
      makePDF = () => {
        throw new Error("not supported");
      };
    }
  });

  // mobi.js
  var mobi_exports = {};
  __export(mobi_exports, {
    MOBI: () => MOBI,
    isMOBI: () => isMOBI
  });
  function rawBytesToString(uint8Array) {
    const chunkSize = 32768;
    let result = "";
    for (let i2 = 0; i2 < uint8Array.length; i2 += chunkSize) {
      result += String.fromCharCode.apply(null, uint8Array.subarray(i2, i2 + chunkSize));
    }
    return result;
  }
  var unescapeHTML, MIME2, PDB_HEADER, PALMDOC_HEADER, MOBI_HEADER, KF8_HEADER, EXTH_HEADER, INDX_HEADER, TAGX_HEADER, HUFF_HEADER, CDIC_HEADER, FDST_HEADER, FONT_HEADER, MOBI_ENCODING, EXTH_RECORD_TYPE, MOBI_LANG, concatTypedArray, concatTypedArray3, decoder, getString, getUint, getStruct, getDecoder, getVarLen, getVarLenFromEnd, countBitsSet, countUnsetEnd, decompressPalmDOC, read32Bits, huffcdic, getIndexData, getNCX, getEXTH, getFont, isMOBI, PDB, MOBI, mbpPagebreakRegex, fileposRegex, getIndent, MOBI6, kindleResourceRegex, kindlePosRegex, parseResourceURI, parsePosURI, makePosURI, getFragmentSelector, replaceSeries2, getPageSpread2, KF8;
  var init_mobi = __esm({
    "mobi.js"() {
      unescapeHTML = (str) => {
        if (!str) return "";
        const textarea = document.createElement("textarea");
        textarea.innerHTML = str;
        return textarea.value;
      };
      MIME2 = {
        XML: "application/xml",
        XHTML: "application/xhtml+xml",
        HTML: "text/html",
        CSS: "text/css",
        SVG: "image/svg+xml"
      };
      PDB_HEADER = {
        name: [0, 32, "string"],
        type: [60, 4, "string"],
        creator: [64, 4, "string"],
        numRecords: [76, 2, "uint"]
      };
      PALMDOC_HEADER = {
        compression: [0, 2, "uint"],
        numTextRecords: [8, 2, "uint"],
        recordSize: [10, 2, "uint"],
        encryption: [12, 2, "uint"]
      };
      MOBI_HEADER = {
        magic: [16, 4, "string"],
        length: [20, 4, "uint"],
        type: [24, 4, "uint"],
        encoding: [28, 4, "uint"],
        uid: [32, 4, "uint"],
        version: [36, 4, "uint"],
        titleOffset: [84, 4, "uint"],
        titleLength: [88, 4, "uint"],
        localeRegion: [94, 1, "uint"],
        localeLanguage: [95, 1, "uint"],
        resourceStart: [108, 4, "uint"],
        huffcdic: [112, 4, "uint"],
        numHuffcdic: [116, 4, "uint"],
        exthFlag: [128, 4, "uint"],
        trailingFlags: [240, 4, "uint"],
        indx: [244, 4, "uint"]
      };
      KF8_HEADER = {
        resourceStart: [108, 4, "uint"],
        fdst: [192, 4, "uint"],
        numFdst: [196, 4, "uint"],
        frag: [248, 4, "uint"],
        skel: [252, 4, "uint"],
        guide: [260, 4, "uint"]
      };
      EXTH_HEADER = {
        magic: [0, 4, "string"],
        length: [4, 4, "uint"],
        count: [8, 4, "uint"]
      };
      INDX_HEADER = {
        magic: [0, 4, "string"],
        length: [4, 4, "uint"],
        type: [8, 4, "uint"],
        idxt: [20, 4, "uint"],
        numRecords: [24, 4, "uint"],
        encoding: [28, 4, "uint"],
        language: [32, 4, "uint"],
        total: [36, 4, "uint"],
        ordt: [40, 4, "uint"],
        ligt: [44, 4, "uint"],
        numLigt: [48, 4, "uint"],
        numCncx: [52, 4, "uint"]
      };
      TAGX_HEADER = {
        magic: [0, 4, "string"],
        length: [4, 4, "uint"],
        numControlBytes: [8, 4, "uint"]
      };
      HUFF_HEADER = {
        magic: [0, 4, "string"],
        offset1: [8, 4, "uint"],
        offset2: [12, 4, "uint"]
      };
      CDIC_HEADER = {
        magic: [0, 4, "string"],
        length: [4, 4, "uint"],
        numEntries: [8, 4, "uint"],
        codeLength: [12, 4, "uint"]
      };
      FDST_HEADER = {
        magic: [0, 4, "string"],
        numEntries: [8, 4, "uint"]
      };
      FONT_HEADER = {
        flags: [8, 4, "uint"],
        dataStart: [12, 4, "uint"],
        keyLength: [16, 4, "uint"],
        keyStart: [20, 4, "uint"]
      };
      MOBI_ENCODING = {
        1252: "windows-1252",
        65001: "utf-8"
      };
      EXTH_RECORD_TYPE = {
        100: ["creator", "string", true],
        101: ["publisher"],
        103: ["description"],
        104: ["isbn"],
        105: ["subject", "string", true],
        106: ["date"],
        108: ["contributor", "string", true],
        109: ["rights"],
        110: ["subjectCode", "string", true],
        112: ["source", "string", true],
        113: ["asin"],
        121: ["boundary", "uint"],
        122: ["fixedLayout"],
        125: ["numResources", "uint"],
        126: ["originalResolution"],
        127: ["zeroGutter"],
        128: ["zeroMargin"],
        129: ["coverURI"],
        132: ["regionMagnification"],
        201: ["coverOffset", "uint"],
        202: ["thumbnailOffset", "uint"],
        503: ["title"],
        524: ["language", "string", true],
        527: ["pageProgressionDirection"]
      };
      MOBI_LANG = {
        1: [
          "ar",
          "ar-SA",
          "ar-IQ",
          "ar-EG",
          "ar-LY",
          "ar-DZ",
          "ar-MA",
          "ar-TN",
          "ar-OM",
          "ar-YE",
          "ar-SY",
          "ar-JO",
          "ar-LB",
          "ar-KW",
          "ar-AE",
          "ar-BH",
          "ar-QA"
        ],
        2: ["bg"],
        3: ["ca"],
        4: ["zh", "zh-TW", "zh-CN", "zh-HK", "zh-SG"],
        5: ["cs"],
        6: ["da"],
        7: ["de", "de-DE", "de-CH", "de-AT", "de-LU", "de-LI"],
        8: ["el"],
        9: [
          "en",
          "en-US",
          "en-GB",
          "en-AU",
          "en-CA",
          "en-NZ",
          "en-IE",
          "en-ZA",
          "en-JM",
          null,
          "en-BZ",
          "en-TT",
          "en-ZW",
          "en-PH"
        ],
        10: [
          "es",
          "es-ES",
          "es-MX",
          null,
          "es-GT",
          "es-CR",
          "es-PA",
          "es-DO",
          "es-VE",
          "es-CO",
          "es-PE",
          "es-AR",
          "es-EC",
          "es-CL",
          "es-UY",
          "es-PY",
          "es-BO",
          "es-SV",
          "es-HN",
          "es-NI",
          "es-PR"
        ],
        11: ["fi"],
        12: ["fr", "fr-FR", "fr-BE", "fr-CA", "fr-CH", "fr-LU", "fr-MC"],
        13: ["he"],
        14: ["hu"],
        15: ["is"],
        16: ["it", "it-IT", "it-CH"],
        17: ["ja"],
        18: ["ko"],
        19: ["nl", "nl-NL", "nl-BE"],
        20: ["no", "nb", "nn"],
        21: ["pl"],
        22: ["pt", "pt-BR", "pt-PT"],
        23: ["rm"],
        24: ["ro"],
        25: ["ru"],
        26: ["hr", null, "sr"],
        27: ["sk"],
        28: ["sq"],
        29: ["sv", "sv-SE", "sv-FI"],
        30: ["th"],
        31: ["tr"],
        32: ["ur"],
        33: ["id"],
        34: ["uk"],
        35: ["be"],
        36: ["sl"],
        37: ["et"],
        38: ["lv"],
        39: ["lt"],
        41: ["fa"],
        42: ["vi"],
        43: ["hy"],
        44: ["az"],
        45: ["eu"],
        46: ["hsb"],
        47: ["mk"],
        48: ["st"],
        49: ["ts"],
        50: ["tn"],
        52: ["xh"],
        53: ["zu"],
        54: ["af"],
        55: ["ka"],
        56: ["fo"],
        57: ["hi"],
        58: ["mt"],
        59: ["se"],
        62: ["ms"],
        63: ["kk"],
        65: ["sw"],
        67: ["uz", null, "uz-UZ"],
        68: ["tt"],
        69: ["bn"],
        70: ["pa"],
        71: ["gu"],
        72: ["or"],
        73: ["ta"],
        74: ["te"],
        75: ["kn"],
        76: ["ml"],
        77: ["as"],
        78: ["mr"],
        79: ["sa"],
        82: ["cy", "cy-GB"],
        83: ["gl", "gl-ES"],
        87: ["kok"],
        97: ["ne"],
        98: ["fy"]
      };
      concatTypedArray = (a2, b2) => {
        const result = new a2.constructor(a2.length + b2.length);
        result.set(a2);
        result.set(b2, a2.length);
        return result;
      };
      concatTypedArray3 = (a2, b2, c) => {
        const result = new a2.constructor(a2.length + b2.length + c.length);
        result.set(a2);
        result.set(b2, a2.length);
        result.set(c, a2.length + b2.length);
        return result;
      };
      decoder = new TextDecoder();
      getString = (buffer) => decoder.decode(buffer);
      getUint = (buffer) => {
        if (!buffer) return;
        const l2 = buffer.byteLength;
        const func = l2 === 4 ? "getUint32" : l2 === 2 ? "getUint16" : "getUint8";
        return new DataView(buffer)[func](0);
      };
      getStruct = (def, buffer) => Object.fromEntries(Array.from(Object.entries(def)).map(([key, [start, len, type]]) => [
        key,
        (type === "string" ? getString : getUint)(buffer.slice(start, start + len))
      ]));
      getDecoder = (x3) => new TextDecoder(MOBI_ENCODING[x3]);
      getVarLen = (byteArray, i2 = 0) => {
        let value = 0, length = 0;
        for (const byte of byteArray.subarray(i2, i2 + 4)) {
          value = value << 7 | (byte & 127) >>> 0;
          length++;
          if (byte & 128) break;
        }
        return { value, length };
      };
      getVarLenFromEnd = (byteArray) => {
        let value = 0;
        for (const byte of byteArray.subarray(-4)) {
          if (byte & 128) value = 0;
          value = value << 7 | byte & 127;
        }
        return value;
      };
      countBitsSet = (x3) => {
        let count = 0;
        for (; x3 > 0; x3 = x3 >> 1) if ((x3 & 1) === 1) count++;
        return count;
      };
      countUnsetEnd = (x3) => {
        let count = 0;
        while ((x3 & 1) === 0) x3 = x3 >> 1, count++;
        return count;
      };
      decompressPalmDOC = (array) => {
        let output = [];
        for (let i2 = 0; i2 < array.length; i2++) {
          const byte = array[i2];
          if (byte === 0) output.push(0);
          else if (byte <= 8)
            for (const x3 of array.subarray(i2 + 1, (i2 += byte) + 1))
              output.push(x3);
          else if (byte <= 127) output.push(byte);
          else if (byte <= 191) {
            const bytes = byte << 8 | array[i2++ + 1];
            const distance = (bytes & 16383) >>> 3;
            const length = (bytes & 7) + 3;
            for (let j = 0; j < length; j++)
              output.push(output[output.length - distance]);
          } else output.push(32, byte ^ 128);
        }
        return Uint8Array.from(output);
      };
      read32Bits = (byteArray, from) => {
        const startByte = from >> 3;
        const end = from + 32;
        const endByte = end >> 3;
        let bits = 0n;
        for (let i2 = startByte; i2 <= endByte; i2++)
          bits = bits << 8n | BigInt(byteArray[i2] ?? 0);
        return bits >> 8n - BigInt(end & 7) & 0xffffffffn;
      };
      huffcdic = async (mobi, loadRecord) => {
        const huffRecord = await loadRecord(mobi.huffcdic);
        const { magic, offset1, offset2 } = getStruct(HUFF_HEADER, huffRecord);
        if (magic !== "HUFF") throw new Error("Invalid HUFF record");
        const table1 = Array.from({ length: 256 }, (_, i2) => offset1 + i2 * 4).map((offset) => getUint(huffRecord.slice(offset, offset + 4))).map((x3) => [x3 & 128, x3 & 31, x3 >>> 8]);
        const table2 = [null].concat(Array.from({ length: 32 }, (_, i2) => offset2 + i2 * 8).map((offset) => [
          getUint(huffRecord.slice(offset, offset + 4)),
          getUint(huffRecord.slice(offset + 4, offset + 8))
        ]));
        const dictionary = [];
        for (let i2 = 1; i2 < mobi.numHuffcdic; i2++) {
          const record = await loadRecord(mobi.huffcdic + i2);
          const cdic = getStruct(CDIC_HEADER, record);
          if (cdic.magic !== "CDIC") throw new Error("Invalid CDIC record");
          const n2 = Math.min(1 << cdic.codeLength, cdic.numEntries - dictionary.length);
          const buffer = record.slice(cdic.length);
          for (let i3 = 0; i3 < n2; i3++) {
            const offset = getUint(buffer.slice(i3 * 2, i3 * 2 + 2));
            const x3 = getUint(buffer.slice(offset, offset + 2));
            const length = x3 & 32767;
            const decompressed = x3 & 32768;
            const value = new Uint8Array(
              buffer.slice(offset + 2, offset + 2 + length)
            );
            dictionary.push([value, decompressed]);
          }
        }
        const decompress = (byteArray) => {
          let output = new Uint8Array();
          const bitLength = byteArray.byteLength * 8;
          for (let i2 = 0; i2 < bitLength; ) {
            const bits = Number(read32Bits(byteArray, i2));
            let [found, codeLength, value] = table1[bits >>> 24];
            if (!found) {
              while (bits >>> 32 - codeLength < table2[codeLength][0])
                codeLength += 1;
              value = table2[codeLength][1];
            }
            if ((i2 += codeLength) > bitLength) break;
            const code = value - (bits >>> 32 - codeLength);
            let [result, decompressed] = dictionary[code];
            if (!decompressed) {
              result = decompress(result);
              dictionary[code] = [result, true];
            }
            output = concatTypedArray(output, result);
          }
          return output;
        };
        return decompress;
      };
      getIndexData = async (indxIndex, loadRecord) => {
        const indxRecord = await loadRecord(indxIndex);
        const indx = getStruct(INDX_HEADER, indxRecord);
        if (indx.magic !== "INDX") throw new Error("Invalid INDX record");
        const decoder2 = getDecoder(indx.encoding);
        const tagxBuffer = indxRecord.slice(indx.length);
        const tagx = getStruct(TAGX_HEADER, tagxBuffer);
        if (tagx.magic !== "TAGX") throw new Error("Invalid TAGX section");
        const numTags = (tagx.length - 12) / 4;
        const tagTable = Array.from({ length: numTags }, (_, i2) => new Uint8Array(tagxBuffer.slice(12 + i2 * 4, 12 + i2 * 4 + 4)));
        const cncx = {};
        let cncxRecordOffset = 0;
        for (let i2 = 0; i2 < indx.numCncx; i2++) {
          const record = await loadRecord(indxIndex + indx.numRecords + i2 + 1);
          const array = new Uint8Array(record);
          for (let pos = 0; pos < array.byteLength; ) {
            const index = pos;
            const { value, length } = getVarLen(array, pos);
            pos += length;
            const result = record.slice(pos, pos + value);
            pos += value;
            cncx[cncxRecordOffset + index] = decoder2.decode(result);
          }
          cncxRecordOffset += 65536;
        }
        const table = [];
        for (let i2 = 0; i2 < indx.numRecords; i2++) {
          const record = await loadRecord(indxIndex + 1 + i2);
          const array = new Uint8Array(record);
          const indx2 = getStruct(INDX_HEADER, record);
          if (indx2.magic !== "INDX") throw new Error("Invalid INDX record");
          for (let j = 0; j < indx2.numRecords; j++) {
            const offsetOffset = indx2.idxt + 4 + 2 * j;
            const offset = getUint(record.slice(offsetOffset, offsetOffset + 2));
            const length = getUint(record.slice(offset, offset + 1));
            const name = getString(record.slice(offset + 1, offset + 1 + length));
            const tags = [];
            const startPos = offset + 1 + length;
            let controlByteIndex = 0;
            let pos = startPos + tagx.numControlBytes;
            for (const [tag, numValues, mask, end] of tagTable) {
              if (end & 1) {
                controlByteIndex++;
                continue;
              }
              const offset2 = startPos + controlByteIndex;
              const value = getUint(record.slice(offset2, offset2 + 1)) & mask;
              if (value === mask) {
                if (countBitsSet(mask) > 1) {
                  const { value: value2, length: length2 } = getVarLen(array, pos);
                  tags.push([tag, null, value2, numValues]);
                  pos += length2;
                } else tags.push([tag, 1, null, numValues]);
              } else tags.push([tag, value >> countUnsetEnd(mask), null, numValues]);
            }
            const tagMap = {};
            for (const [tag, valueCount, valueBytes, numValues] of tags) {
              const values = [];
              if (valueCount != null) {
                for (let i3 = 0; i3 < valueCount * numValues; i3++) {
                  const { value, length: length2 } = getVarLen(array, pos);
                  values.push(value);
                  pos += length2;
                }
              } else {
                let count = 0;
                while (count < valueBytes) {
                  const { value, length: length2 } = getVarLen(array, pos);
                  values.push(value);
                  pos += length2;
                  count += length2;
                }
              }
              tagMap[tag] = values;
            }
            table.push({ name, tagMap });
          }
        }
        return { table, cncx };
      };
      getNCX = async (indxIndex, loadRecord) => {
        const { table, cncx } = await getIndexData(indxIndex, loadRecord);
        const items = table.map(({ tagMap }, index) => ({
          index,
          offset: tagMap[1]?.[0],
          size: tagMap[2]?.[0],
          label: cncx[tagMap[3]] ?? "",
          headingLevel: tagMap[4]?.[0],
          pos: tagMap[6],
          parent: tagMap[21]?.[0],
          firstChild: tagMap[22]?.[0],
          lastChild: tagMap[23]?.[0]
        }));
        const getChildren = (item) => {
          if (item.firstChild == null) return item;
          item.children = items.filter((x3) => x3.parent === item.index).map(getChildren);
          return item;
        };
        return items.filter((item) => item.headingLevel === 0).map(getChildren);
      };
      getEXTH = (buf, encoding) => {
        const { magic, count } = getStruct(EXTH_HEADER, buf);
        if (magic !== "EXTH") throw new Error("Invalid EXTH header");
        const decoder2 = getDecoder(encoding);
        const results = {};
        let offset = 12;
        for (let i2 = 0; i2 < count; i2++) {
          const type = getUint(buf.slice(offset, offset + 4));
          const length = getUint(buf.slice(offset + 4, offset + 8));
          if (type in EXTH_RECORD_TYPE) {
            const [name, typ, many] = EXTH_RECORD_TYPE[type];
            const data = buf.slice(offset + 8, offset + length);
            const value = typ === "uint" ? getUint(data) : decoder2.decode(data);
            if (many) {
              results[name] ??= [];
              results[name].push(value);
            } else results[name] = value;
          }
          offset += length;
        }
        return results;
      };
      getFont = async (buf, unzlib) => {
        const { flags, dataStart, keyLength, keyStart } = getStruct(FONT_HEADER, buf);
        const array = new Uint8Array(buf.slice(dataStart));
        if (flags & 2) {
          const bytes = keyLength === 16 ? 1024 : 1040;
          const key = new Uint8Array(buf.slice(keyStart, keyStart + keyLength));
          const length = Math.min(bytes, array.length);
          for (var i2 = 0; i2 < length; i2++) array[i2] = array[i2] ^ key[i2 % key.length];
        }
        if (flags & 1) try {
          return await unzlib(array);
        } catch (e2) {
          console.warn(e2);
          console.warn("Failed to decompress font");
        }
        return array;
      };
      isMOBI = async (file) => {
        const magic = getString(await file.slice(60, 68).arrayBuffer());
        return magic === "BOOKMOBI";
      };
      PDB = class {
        #file;
        #offsets;
        pdb;
        async open(file) {
          this.#file = file;
          const pdb = getStruct(PDB_HEADER, await file.slice(0, 78).arrayBuffer());
          this.pdb = pdb;
          const buffer = await file.slice(78, 78 + pdb.numRecords * 8).arrayBuffer();
          this.#offsets = Array.from(
            { length: pdb.numRecords },
            (_, i2) => getUint(buffer.slice(i2 * 8, i2 * 8 + 4))
          ).map((x3, i2, a2) => [x3, a2[i2 + 1]]);
        }
        loadRecord(index) {
          const offsets = this.#offsets[index];
          if (!offsets) throw new RangeError("Record index out of bounds");
          return this.#file.slice(...offsets).arrayBuffer();
        }
        async loadMagic(index) {
          const start = this.#offsets[index][0];
          return getString(await this.#file.slice(start, start + 4).arrayBuffer());
        }
      };
      MOBI = class extends PDB {
        #start = 0;
        #resourceStart;
        #decoder;
        #encoder;
        #decompress;
        #removeTrailingEntries;
        constructor({ unzlib }) {
          super();
          this.unzlib = unzlib;
        }
        async open(file) {
          await super.open(file);
          this.headers = this.#getHeaders(await super.loadRecord(0));
          this.#resourceStart = this.headers.mobi.resourceStart;
          let isKF8 = this.headers.mobi.version >= 8;
          if (!isKF8) {
            const boundary = this.headers.exth?.boundary;
            if (boundary < 4294967295) try {
              this.headers = this.#getHeaders(await super.loadRecord(boundary));
              this.#start = boundary;
              isKF8 = true;
            } catch (e2) {
              console.warn(e2);
              console.warn("Failed to open KF8; falling back to MOBI");
            }
          }
          await this.#setup();
          return isKF8 ? new KF8(this).init() : new MOBI6(this).init();
        }
        #getHeaders(buf) {
          const palmdoc = getStruct(PALMDOC_HEADER, buf);
          const mobi = getStruct(MOBI_HEADER, buf);
          if (mobi.magic !== "MOBI") throw new Error("Missing MOBI header");
          const { titleOffset, titleLength, localeLanguage, localeRegion } = mobi;
          mobi.title = buf.slice(titleOffset, titleOffset + titleLength);
          const lang = MOBI_LANG[localeLanguage];
          mobi.language = lang?.[localeRegion >> 2] ?? lang?.[0];
          const exth = mobi.exthFlag & 64 ? getEXTH(buf.slice(mobi.length + 16), mobi.encoding) : null;
          const kf8 = mobi.version >= 8 ? getStruct(KF8_HEADER, buf) : null;
          return { palmdoc, mobi, exth, kf8 };
        }
        async #setup() {
          const { palmdoc, mobi } = this.headers;
          this.#decoder = getDecoder(mobi.encoding);
          this.#encoder = new TextEncoder();
          const { compression } = palmdoc;
          this.#decompress = compression === 1 ? (f2) => f2 : compression === 2 ? decompressPalmDOC : compression === 17480 ? await huffcdic(mobi, this.loadRecord.bind(this)) : null;
          if (!this.#decompress) throw new Error("Unknown compression type");
          const { trailingFlags } = mobi;
          const multibyte = trailingFlags & 1;
          const numTrailingEntries = countBitsSet(trailingFlags >>> 1);
          this.#removeTrailingEntries = (array) => {
            for (let i2 = 0; i2 < numTrailingEntries; i2++) {
              const length = getVarLenFromEnd(array);
              array = array.subarray(0, -length);
            }
            if (multibyte) {
              const length = (array[array.length - 1] & 3) + 1;
              array = array.subarray(0, -length);
            }
            return array;
          };
        }
        decode(...args) {
          return this.#decoder.decode(...args);
        }
        encode(...args) {
          return this.#encoder.encode(...args);
        }
        loadRecord(index) {
          return super.loadRecord(this.#start + index);
        }
        loadMagic(index) {
          return super.loadMagic(this.#start + index);
        }
        loadText(index) {
          return this.loadRecord(index + 1).then((buf) => new Uint8Array(buf)).then(this.#removeTrailingEntries).then(this.#decompress);
        }
        async loadResource(index) {
          const buf = await super.loadRecord(this.#resourceStart + index);
          const magic = getString(buf.slice(0, 4));
          if (magic === "FONT") return getFont(buf, this.unzlib);
          if (magic === "VIDE" || magic === "AUDI") return buf.slice(12);
          return buf;
        }
        getNCX() {
          const index = this.headers.mobi.indx;
          if (index < 4294967295) return getNCX(index, this.loadRecord.bind(this));
        }
        getMetadata() {
          const { mobi, exth } = this.headers;
          return {
            identifier: mobi.uid.toString(),
            title: unescapeHTML(exth?.title || this.decode(mobi.title)),
            author: exth?.creator?.map(unescapeHTML),
            publisher: unescapeHTML(exth?.publisher),
            language: exth?.language ?? mobi.language,
            published: exth?.date,
            description: unescapeHTML(exth?.description),
            subject: exth?.subject?.map(unescapeHTML),
            rights: unescapeHTML(exth?.rights),
            contributor: exth?.contributor
          };
        }
        async getCover() {
          const { exth } = this.headers;
          const offset = exth?.coverOffset < 4294967295 ? exth?.coverOffset : exth?.thumbnailOffset < 4294967295 ? exth?.thumbnailOffset : null;
          if (offset != null) {
            const buf = await this.loadResource(offset);
            return new Blob([buf]);
          }
        }
      };
      mbpPagebreakRegex = /<\s*(?:mbp:)?pagebreak[^>]*>/gi;
      fileposRegex = /<[^<>]+filepos=['"]{0,1}(\d+)[^<>]*>/gi;
      getIndent = (el) => {
        let x3 = 0;
        while (el) {
          const parent = el.parentElement;
          if (parent) {
            const tag = parent.tagName.toLowerCase();
            if (tag === "p") x3 += 1.5;
            else if (tag === "blockquote") x3 += 2;
          }
          el = parent;
        }
        return x3;
      };
      MOBI6 = class {
        parser = new DOMParser();
        serializer = new XMLSerializer();
        #resourceCache = /* @__PURE__ */ new Map();
        #textCache = /* @__PURE__ */ new Map();
        #cache = /* @__PURE__ */ new Map();
        #sections;
        #fileposList = [];
        #type = MIME2.HTML;
        constructor(mobi) {
          this.mobi = mobi;
        }
        async init() {
          const recordBuffers = [];
          for (let i2 = 0; i2 < this.mobi.headers.palmdoc.numTextRecords; i2++) {
            const buf = await this.mobi.loadText(i2);
            recordBuffers.push(buf);
          }
          const totalLength = recordBuffers.reduce((sum, buf) => sum + buf.byteLength, 0);
          const array = new Uint8Array(totalLength);
          recordBuffers.reduce((offset, buf) => {
            array.set(new Uint8Array(buf), offset);
            return offset + buf.byteLength;
          }, 0);
          const str = rawBytesToString(array);
          this.#sections = [0].concat(Array.from(str.matchAll(mbpPagebreakRegex), (m3) => m3.index)).map((start, i2, a2) => {
            const end = a2[i2 + 1] ?? array.length;
            return { book: this, raw: array.subarray(start, end) };
          }).map((section, i2, arr) => {
            section.start = arr[i2 - 1]?.end ?? 0;
            section.end = section.start + section.raw.byteLength;
            return section;
          });
          this.sections = this.#sections.map((section, index) => ({
            id: index,
            load: () => this.loadSection(section),
            createDocument: () => this.createDocument(section),
            size: section.end - section.start
          }));
          try {
            this.landmarks = await this.getGuide();
            const tocHref = this.landmarks.find(({ type }) => type?.includes("toc"))?.href;
            if (tocHref) {
              const { index } = this.resolveHref(tocHref);
              const doc = await this.sections[index].createDocument();
              let lastItem;
              let lastLevel = 0;
              let lastIndent = 0;
              const lastLevelOfIndent = /* @__PURE__ */ new Map();
              const lastParentOfLevel = /* @__PURE__ */ new Map();
              this.toc = Array.from(doc.querySelectorAll("a[filepos]")).reduce((arr, a2) => {
                const indent = getIndent(a2);
                const item = {
                  label: a2.innerText?.trim() ?? "",
                  href: `filepos:${a2.getAttribute("filepos")}`
                };
                const level = indent > lastIndent ? lastLevel + 1 : indent === lastIndent ? lastLevel : lastLevelOfIndent.get(indent) ?? Math.max(0, lastLevel - 1);
                if (level > lastLevel) {
                  if (lastItem) {
                    lastItem.subitems ??= [];
                    lastItem.subitems.push(item);
                    lastParentOfLevel.set(level, lastItem);
                  } else arr.push(item);
                } else {
                  const parent = lastParentOfLevel.get(level);
                  if (parent) parent.subitems.push(item);
                  else arr.push(item);
                }
                lastItem = item;
                lastLevel = level;
                lastIndent = indent;
                lastLevelOfIndent.set(indent, level);
                return arr;
              }, []);
            }
          } catch (e2) {
            console.warn(e2);
          }
          this.#fileposList = [...new Set(
            Array.from(str.matchAll(fileposRegex), (m3) => m3[1])
          )].map((filepos) => ({ filepos, number: Number(filepos) })).sort((a2, b2) => a2.number - b2.number);
          this.metadata = this.mobi.getMetadata();
          this.getCover = this.mobi.getCover.bind(this.mobi);
          return this;
        }
        async getGuide() {
          const doc = await this.createDocument(this.#sections[0]);
          return Array.from(doc.getElementsByTagName("reference"), (ref) => ({
            label: ref.getAttribute("title"),
            type: ref.getAttribute("type")?.split(/\s/),
            href: `filepos:${ref.getAttribute("filepos")}`
          }));
        }
        async loadResource(index) {
          if (this.#resourceCache.has(index)) return this.#resourceCache.get(index);
          const raw = await this.mobi.loadResource(index);
          const url = URL.createObjectURL(new Blob([raw]));
          this.#resourceCache.set(index, url);
          return url;
        }
        async loadRecindex(recindex) {
          return this.loadResource(Number(recindex) - 1);
        }
        async replaceResources(doc) {
          for (const img of doc.querySelectorAll("img[recindex]")) {
            const recindex = img.getAttribute("recindex");
            try {
              img.src = await this.loadRecindex(recindex);
            } catch {
              console.warn(`Failed to load image ${recindex}`);
            }
          }
          for (const media of doc.querySelectorAll("[mediarecindex]")) {
            const mediarecindex = media.getAttribute("mediarecindex");
            const recindex = media.getAttribute("recindex");
            try {
              media.src = await this.loadRecindex(mediarecindex);
              if (recindex) media.poster = await this.loadRecindex(recindex);
            } catch {
              console.warn(`Failed to load media ${mediarecindex}`);
            }
          }
          for (const a2 of doc.querySelectorAll("[filepos]")) {
            const filepos = a2.getAttribute("filepos");
            a2.href = `filepos:${filepos}`;
          }
        }
        async loadText(section) {
          if (this.#textCache.has(section)) return this.#textCache.get(section);
          const { raw } = section;
          const fileposList = this.#fileposList.filter(({ number }) => number >= section.start && number < section.end).map((obj) => ({ ...obj, offset: obj.number - section.start }));
          let arr = raw;
          if (fileposList.length) {
            arr = raw.subarray(0, fileposList[0].offset);
            fileposList.forEach(({ filepos, offset }, i2) => {
              const next = fileposList[i2 + 1];
              const a2 = this.mobi.encode(`<a id="filepos${filepos}"></a>`);
              arr = concatTypedArray3(arr, a2, raw.subarray(offset, next?.offset));
            });
          }
          const str = this.mobi.decode(arr).replaceAll(mbpPagebreakRegex, "");
          this.#textCache.set(section, str);
          return str;
        }
        async createDocument(section) {
          const str = await this.loadText(section);
          return this.parser.parseFromString(str, this.#type);
        }
        async loadSection(section) {
          if (this.#cache.has(section)) return this.#cache.get(section);
          const doc = await this.createDocument(section);
          const style = doc.createElement("style");
          doc.head.append(style);
          style.append(doc.createTextNode(`blockquote {
            margin-block-start: 0;
            margin-block-end: 0;
            margin-inline-start: 1em;
            margin-inline-end: 0;
        }`));
          await this.replaceResources(doc);
          const result = this.serializer.serializeToString(doc);
          const url = URL.createObjectURL(new Blob([result], { type: this.#type }));
          this.#cache.set(section, url);
          return url;
        }
        resolveHref(href) {
          const filepos = href.match(/filepos:(.*)/)[1];
          const number = Number(filepos);
          const index = this.#sections.findIndex((section) => section.end > number);
          const anchor = (doc) => doc.getElementById(`filepos${filepos}`);
          return { index, anchor };
        }
        splitTOCHref(href) {
          const filepos = href.match(/filepos:(.*)/)[1];
          const number = Number(filepos);
          const index = this.#sections.findIndex((section) => section.end > number);
          return [index, `filepos${filepos}`];
        }
        getTOCFragment(doc, id) {
          return doc.getElementById(id);
        }
        isExternal(uri) {
          return /^(?!blob|filepos)\w+:/i.test(uri);
        }
        destroy() {
          for (const url of this.#resourceCache.values()) URL.revokeObjectURL(url);
          for (const url of this.#cache.values()) URL.revokeObjectURL(url);
        }
      };
      kindleResourceRegex = /kindle:(flow|embed):(\w+)(?:\?mime=(\w+\/[-+.\w]+))?/;
      kindlePosRegex = /kindle:pos:fid:(\w+):off:(\w+)/;
      parseResourceURI = (str) => {
        const [resourceType, id, type] = str.match(kindleResourceRegex).slice(1);
        return { resourceType, id: parseInt(id, 32), type };
      };
      parsePosURI = (str) => {
        const [fid, off] = str.match(kindlePosRegex).slice(1);
        return { fid: parseInt(fid, 32), off: parseInt(off, 32) };
      };
      makePosURI = (fid = 0, off = 0) => `kindle:pos:fid:${fid.toString(32).toUpperCase().padStart(4, "0")}:off:${off.toString(32).toUpperCase().padStart(10, "0")}`;
      getFragmentSelector = (str) => {
        const match = str.match(/\s(id|name|aid)\s*=\s*['"]([^'"]*)['"]/i);
        if (!match) return;
        const [, attr, value] = match;
        return `[${attr}="${CSS.escape(value)}"]`;
      };
      replaceSeries2 = async (str, regex, f2) => {
        const matches = [];
        str.replace(regex, (...args) => (matches.push(args), null));
        const results = [];
        for (const args of matches) results.push(await f2(...args));
        return str.replace(regex, () => results.shift());
      };
      getPageSpread2 = (properties) => {
        for (const p2 of properties) {
          if (p2 === "page-spread-left" || p2 === "rendition:page-spread-left")
            return "left";
          if (p2 === "page-spread-right" || p2 === "rendition:page-spread-right")
            return "right";
          if (p2 === "rendition:page-spread-center") return "center";
        }
      };
      KF8 = class {
        parser = new DOMParser();
        serializer = new XMLSerializer();
        transformTarget = new EventTarget();
        #cache = /* @__PURE__ */ new Map();
        #fragmentOffsets = /* @__PURE__ */ new Map();
        #fragmentSelectors = /* @__PURE__ */ new Map();
        #tables = {};
        #sections;
        #fullRawLength;
        #rawHead = new Uint8Array();
        #rawTail = new Uint8Array();
        #lastLoadedHead = -1;
        #lastLoadedTail = -1;
        #type = MIME2.XHTML;
        #inlineMap = /* @__PURE__ */ new Map();
        constructor(mobi) {
          this.mobi = mobi;
        }
        async init() {
          const loadRecord = this.mobi.loadRecord.bind(this.mobi);
          const { kf8 } = this.mobi.headers;
          try {
            const fdstBuffer = await loadRecord(kf8.fdst);
            const fdst = getStruct(FDST_HEADER, fdstBuffer);
            if (fdst.magic !== "FDST") throw new Error("Missing FDST record");
            const fdstTable = Array.from(
              { length: fdst.numEntries },
              (_, i2) => 12 + i2 * 8
            ).map((offset) => [
              getUint(fdstBuffer.slice(offset, offset + 4)),
              getUint(fdstBuffer.slice(offset + 4, offset + 8))
            ]);
            this.#tables.fdstTable = fdstTable;
            this.#fullRawLength = fdstTable[fdstTable.length - 1][1];
          } catch {
          }
          const skelTable = (await getIndexData(kf8.skel, loadRecord)).table.map(({ name, tagMap }, index) => ({
            index,
            name,
            numFrag: tagMap[1][0],
            offset: tagMap[6][0],
            length: tagMap[6][1]
          }));
          const fragData = await getIndexData(kf8.frag, loadRecord);
          const fragTable = fragData.table.map(({ name, tagMap }) => ({
            insertOffset: parseInt(name),
            selector: fragData.cncx[tagMap[2][0]],
            index: tagMap[4][0],
            offset: tagMap[6][0],
            length: tagMap[6][1]
          }));
          this.#tables.skelTable = skelTable;
          this.#tables.fragTable = fragTable;
          this.#sections = skelTable.reduce((arr, skel) => {
            const last = arr[arr.length - 1];
            const fragStart = last?.fragEnd ?? 0, fragEnd = fragStart + skel.numFrag;
            const frags = fragTable.slice(fragStart, fragEnd);
            const length = skel.length + frags.map((f2) => f2.length).reduce((a2, b2) => a2 + b2, 0);
            const totalLength = (last?.totalLength ?? 0) + length;
            return arr.concat({ skel, frags, fragEnd, length, totalLength });
          }, []);
          const resources = await this.getResourcesByMagic(["RESC", "PAGE"]);
          const pageSpreads = /* @__PURE__ */ new Map();
          if (resources.RESC) {
            const buf = await this.mobi.loadRecord(resources.RESC);
            const str = this.mobi.decode(buf.slice(16)).replace(/\0/g, "");
            const index = str.search(/\?>/);
            const xmlStr = `<package>${str.slice(index)}</package>`;
            const opf = this.parser.parseFromString(xmlStr, MIME2.XML);
            for (const $itemref of opf.querySelectorAll("spine > itemref")) {
              const i2 = parseInt($itemref.getAttribute("skelid"));
              pageSpreads.set(i2, getPageSpread2(
                $itemref.getAttribute("properties")?.split(" ") ?? []
              ));
            }
          }
          this.sections = this.#sections.map((section, index) => section.frags.length ? {
            id: index,
            load: () => this.loadSection(section),
            createDocument: () => this.createDocument(section),
            size: section.length,
            pageSpread: pageSpreads.get(index)
          } : { linear: "no" });
          try {
            const ncx = await this.mobi.getNCX();
            const map = ({ label, pos, children }) => {
              const [fid, off] = pos;
              const href = makePosURI(fid, off);
              const arr = this.#fragmentOffsets.get(fid);
              if (arr) arr.push(off);
              else this.#fragmentOffsets.set(fid, [off]);
              return { label: unescapeHTML(label), href, subitems: children?.map(map) };
            };
            this.toc = ncx?.map(map);
            this.landmarks = await this.getGuide();
          } catch (e2) {
            console.warn(e2);
          }
          const { exth } = this.mobi.headers;
          this.dir = exth.pageProgressionDirection;
          this.rendition = {
            layout: exth.fixedLayout === "true" ? "pre-paginated" : "reflowable",
            viewport: Object.fromEntries(exth.originalResolution?.split("x")?.slice(0, 2)?.map((x3, i2) => [i2 ? "height" : "width", x3]) ?? [])
          };
          this.metadata = this.mobi.getMetadata();
          this.getCover = this.mobi.getCover.bind(this.mobi);
          return this;
        }
        // is this really the only way of getting to RESC, PAGE, etc.?
        async getResourcesByMagic(keys) {
          const results = {};
          const start = this.mobi.headers.kf8.resourceStart;
          const end = this.mobi.pdb.numRecords;
          for (let i2 = start; i2 < end; i2++) {
            try {
              const magic = await this.mobi.loadMagic(i2);
              const match = keys.find((key) => key === magic);
              if (match) results[match] = i2;
            } catch {
            }
          }
          return results;
        }
        async getGuide() {
          const index = this.mobi.headers.kf8.guide;
          if (index < 4294967295) {
            const loadRecord = this.mobi.loadRecord.bind(this.mobi);
            const { table, cncx } = await getIndexData(index, loadRecord);
            return table.map(({ name, tagMap }) => ({
              label: cncx[tagMap[1][0]] ?? "",
              type: name?.split(/\s/),
              href: makePosURI(tagMap[6]?.[0] ?? tagMap[3]?.[0])
            }));
          }
        }
        async loadResourceBlob(str) {
          const { resourceType, id, type } = parseResourceURI(str);
          const raw = resourceType === "flow" ? await this.loadFlow(id) : await this.mobi.loadResource(id - 1);
          const result = [MIME2.XHTML, MIME2.HTML, MIME2.CSS, MIME2.SVG].includes(type) ? await this.replaceResources(this.mobi.decode(raw)) : raw;
          const detail = { data: result, type };
          const event = new CustomEvent("data", { detail });
          this.transformTarget.dispatchEvent(event);
          const newData = await event.detail.data;
          const newType = await event.detail.type;
          const doc = newType === MIME2.SVG ? this.parser.parseFromString(newData, newType) : null;
          return [
            new Blob([newData], { newType }),
            // SVG wrappers need to be inlined
            // as browsers don't allow external resources when loading SVG as an image
            doc?.getElementsByTagNameNS("http://www.w3.org/2000/svg", "image")?.length ? doc.documentElement : null
          ];
        }
        async loadResource(str) {
          if (this.#cache.has(str)) return this.#cache.get(str);
          const [blob, inline] = await this.loadResourceBlob(str);
          const url = inline ? str : URL.createObjectURL(blob);
          if (inline) this.#inlineMap.set(url, inline);
          this.#cache.set(str, url);
          return url;
        }
        replaceResources(str) {
          const regex = new RegExp(kindleResourceRegex, "g");
          return replaceSeries2(str, regex, this.loadResource.bind(this));
        }
        // NOTE: there doesn't seem to be a way to access text randomly?
        // how to know the decompressed size of the records without decompressing?
        // 4096 is just the maximum size
        async loadRaw(start, end) {
          const distanceHead = end - this.#rawHead.length;
          const distanceEnd = this.#fullRawLength == null ? Infinity : this.#fullRawLength - this.#rawTail.length - start;
          if (distanceHead < 0 || distanceHead < distanceEnd) {
            while (this.#rawHead.length < end) {
              const index = ++this.#lastLoadedHead;
              const data = await this.mobi.loadText(index);
              this.#rawHead = concatTypedArray(this.#rawHead, data);
            }
            return this.#rawHead.slice(start, end);
          }
          while (this.#fullRawLength - this.#rawTail.length > start) {
            const index = this.mobi.headers.palmdoc.numTextRecords - 1 - ++this.#lastLoadedTail;
            const data = await this.mobi.loadText(index);
            this.#rawTail = concatTypedArray(data, this.#rawTail);
          }
          const rawTailStart = this.#fullRawLength - this.#rawTail.length;
          return this.#rawTail.slice(start - rawTailStart, end - rawTailStart);
        }
        loadFlow(index) {
          if (index < 4294967295)
            return this.loadRaw(...this.#tables.fdstTable[index]);
        }
        async loadText(section) {
          const { skel, frags, length } = section;
          const raw = await this.loadRaw(skel.offset, skel.offset + length);
          let skeleton = raw.slice(0, skel.length);
          for (const frag of frags) {
            const insertOffset = frag.insertOffset - skel.offset;
            const offset = skel.length + frag.offset;
            const fragRaw = raw.slice(offset, offset + frag.length);
            skeleton = concatTypedArray3(
              skeleton.slice(0, insertOffset),
              fragRaw,
              skeleton.slice(insertOffset)
            );
            const offsets = this.#fragmentOffsets.get(frag.index);
            if (offsets) for (const offset2 of offsets) {
              const str = this.mobi.decode(fragRaw.slice(offset2));
              const selector = getFragmentSelector(str);
              this.#setFragmentSelector(frag.index, offset2, selector);
            }
          }
          return this.mobi.decode(skeleton);
        }
        async createDocument(section) {
          const str = await this.loadText(section);
          return this.parser.parseFromString(str, this.#type);
        }
        async loadSection(section) {
          if (this.#cache.has(section)) return this.#cache.get(section);
          const str = await this.loadText(section);
          const replaced = await this.replaceResources(str);
          let doc = this.parser.parseFromString(replaced, this.#type);
          if (doc.querySelector("parsererror") || !doc.documentElement?.namespaceURI) {
            this.#type = MIME2.HTML;
            doc = this.parser.parseFromString(replaced, this.#type);
          }
          for (const [url2, node] of this.#inlineMap) {
            for (const el of doc.querySelectorAll(`img[src="${url2}"]`))
              el.replaceWith(node);
          }
          const url = URL.createObjectURL(
            new Blob([this.serializer.serializeToString(doc)], { type: this.#type })
          );
          this.#cache.set(section, url);
          return url;
        }
        getIndexByFID(fid) {
          return this.#sections.findIndex((section) => section.frags.some((frag) => frag.index === fid));
        }
        #setFragmentSelector(id, offset, selector) {
          const map = this.#fragmentSelectors.get(id);
          if (map) map.set(offset, selector);
          else {
            const map2 = /* @__PURE__ */ new Map();
            this.#fragmentSelectors.set(id, map2);
            map2.set(offset, selector);
          }
        }
        async resolveHref(href) {
          const { fid, off } = parsePosURI(href);
          const index = this.getIndexByFID(fid);
          if (index < 0) return;
          const saved = this.#fragmentSelectors.get(fid)?.get(off);
          if (saved) return { index, anchor: (doc) => doc.querySelector(saved) };
          const { skel, frags } = this.#sections[index];
          const frag = frags.find((frag2) => frag2.index === fid);
          const offset = skel.offset + skel.length + frag.offset;
          const fragRaw = await this.loadRaw(offset, offset + frag.length);
          const str = this.mobi.decode(fragRaw.slice(off));
          const selector = getFragmentSelector(str);
          this.#setFragmentSelector(fid, off, selector);
          const anchor = (doc) => doc.querySelector(selector);
          return { index, anchor };
        }
        splitTOCHref(href) {
          const pos = parsePosURI(href);
          const index = this.getIndexByFID(pos.fid);
          return [index, pos];
        }
        getTOCFragment(doc, { fid, off }) {
          const selector = this.#fragmentSelectors.get(fid)?.get(off);
          return doc.querySelector(selector);
        }
        isExternal(uri) {
          return /^(?!blob|kindle)\w+:/i.test(uri);
        }
        destroy() {
          for (const url of this.#cache.values()) URL.revokeObjectURL(url);
        }
      };
    }
  });

  // vendor/fflate.js
  var fflate_exports = {};
  __export(fflate_exports, {
    unzlibSync: () => U
  });
  function U(r2, n2) {
    return z(r2.subarray((a2 = r2, e2 = n2 && n2.dictionary, (8 != (15 & a2[0]) || a2[0] >> 4 > 7 || (a2[0] << 8 | a2[1]) % 31) && E(6, "invalid zlib data"), (a2[1] >> 5 & 1) == +!e2 && E(6, "invalid zlib data: " + (32 & a2[1] ? "need" : "unexpected") + " dictionary"), 2 + (a2[1] >> 3 & 4)), -4), { i: 2 }, n2 && n2.out, n2 && n2.dictionary);
    var a2, e2;
  }
  var r, n, a, e, i, t, f, o, v, l, w2, u, c, d2, b, s, h2, y, g, p, k2, m2, x2, T, E, z, A, D;
  var init_fflate = __esm({
    "vendor/fflate.js"() {
      r = Uint8Array;
      n = Uint16Array;
      a = Int32Array;
      e = new r([0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0, 0, 0, 0]);
      i = new r([0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13, 0, 0]);
      t = new r([16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]);
      f = function(r2, e2) {
        for (var i2 = new n(31), t2 = 0; t2 < 31; ++t2) i2[t2] = e2 += 1 << r2[t2 - 1];
        var f2 = new a(i2[30]);
        for (t2 = 1; t2 < 30; ++t2) for (var o2 = i2[t2]; o2 < i2[t2 + 1]; ++o2) f2[o2] = o2 - i2[t2] << 5 | t2;
        return { b: i2, r: f2 };
      };
      o = f(e, 2);
      v = o.b;
      l = o.r;
      v[28] = 258, l[258] = 28;
      for (u = f(i, 0).b, c = new n(32768), d2 = 0; d2 < 32768; ++d2) {
        w2 = (43690 & d2) >> 1 | (21845 & d2) << 1;
        w2 = (61680 & (w2 = (52428 & w2) >> 2 | (13107 & w2) << 2)) >> 4 | (3855 & w2) << 4, c[d2] = ((65280 & w2) >> 8 | (255 & w2) << 8) >> 1;
      }
      b = function(r2, a2, e2) {
        for (var i2 = r2.length, t2 = 0, f2 = new n(a2); t2 < i2; ++t2) r2[t2] && ++f2[r2[t2] - 1];
        var o2, v2 = new n(a2);
        for (t2 = 1; t2 < a2; ++t2) v2[t2] = v2[t2 - 1] + f2[t2 - 1] << 1;
        if (e2) {
          o2 = new n(1 << a2);
          var l2 = 15 - a2;
          for (t2 = 0; t2 < i2; ++t2) if (r2[t2]) for (var u = t2 << 4 | r2[t2], d2 = a2 - r2[t2], w2 = v2[r2[t2] - 1]++ << d2, b2 = w2 | (1 << d2) - 1; w2 <= b2; ++w2) o2[c[w2] >> l2] = u;
        } else for (o2 = new n(i2), t2 = 0; t2 < i2; ++t2) r2[t2] && (o2[t2] = c[v2[r2[t2] - 1]++] >> 15 - r2[t2]);
        return o2;
      };
      s = new r(288);
      for (d2 = 0; d2 < 144; ++d2) s[d2] = 8;
      for (d2 = 144; d2 < 256; ++d2) s[d2] = 9;
      for (d2 = 256; d2 < 280; ++d2) s[d2] = 7;
      for (d2 = 280; d2 < 288; ++d2) s[d2] = 8;
      h2 = new r(32);
      for (d2 = 0; d2 < 32; ++d2) h2[d2] = 5;
      y = b(s, 9, 1);
      g = b(h2, 5, 1);
      p = function(r2) {
        for (var n2 = r2[0], a2 = 1; a2 < r2.length; ++a2) r2[a2] > n2 && (n2 = r2[a2]);
        return n2;
      };
      k2 = function(r2, n2, a2) {
        var e2 = n2 / 8 | 0;
        return (r2[e2] | r2[e2 + 1] << 8) >> (7 & n2) & a2;
      };
      m2 = function(r2, n2) {
        var a2 = n2 / 8 | 0;
        return (r2[a2] | r2[a2 + 1] << 8 | r2[a2 + 2] << 16) >> (7 & n2);
      };
      x2 = function(r2) {
        return (r2 + 7) / 8 | 0;
      };
      T = ["unexpected EOF", "invalid block type", "invalid length/literal", "invalid distance", "stream finished", "no stream handler", , "no callback", "invalid UTF-8 data", "extra field too long", "date not in range 1980-2099", "filename too long", "stream finishing", "invalid zip data"];
      E = function(r2, n2, a2) {
        var e2 = new Error(n2 || T[r2]);
        if (e2.code = r2, Error.captureStackTrace && Error.captureStackTrace(e2, E), !a2) throw e2;
        return e2;
      };
      z = function(n2, a2, f2, o2) {
        var l2 = n2.length, c = o2 ? o2.length : 0;
        if (!l2 || a2.f && !a2.l) return f2 || new r(0);
        var d2 = !f2, w2 = d2 || 2 != a2.i, s2 = a2.i;
        d2 && (f2 = new r(3 * l2));
        var h3 = function(n3) {
          var a3 = f2.length;
          if (n3 > a3) {
            var e2 = new r(Math.max(2 * a3, n3));
            e2.set(f2), f2 = e2;
          }
        }, T2 = a2.f || 0, z2 = a2.p || 0, A2 = a2.b || 0, U2 = a2.l, D2 = a2.d, F2 = a2.m, M = a2.n, S = 8 * l2;
        do {
          if (!U2) {
            T2 = k2(n2, z2, 1);
            var I = k2(n2, z2 + 1, 3);
            if (z2 += 3, !I) {
              var O2 = n2[(P = x2(z2) + 4) - 4] | n2[P - 3] << 8, j = P + O2;
              if (j > l2) {
                s2 && E(0);
                break;
              }
              w2 && h3(A2 + O2), f2.set(n2.subarray(P, j), A2), a2.b = A2 += O2, a2.p = z2 = 8 * j, a2.f = T2;
              continue;
            }
            if (1 == I) U2 = y, D2 = g, F2 = 9, M = 5;
            else if (2 == I) {
              var q = k2(n2, z2, 31) + 257, B = k2(n2, z2 + 10, 15) + 4, C = q + k2(n2, z2 + 5, 31) + 1;
              z2 += 14;
              for (var G = new r(C), H = new r(19), J2 = 0; J2 < B; ++J2) H[t[J2]] = k2(n2, z2 + 3 * J2, 7);
              z2 += 3 * B;
              var K2 = p(H), L = (1 << K2) - 1, N2 = b(H, K2, 1);
              for (J2 = 0; J2 < C; ) {
                var P, Q2 = N2[k2(n2, z2, L)];
                if (z2 += 15 & Q2, (P = Q2 >> 4) < 16) G[J2++] = P;
                else {
                  var R = 0, V = 0;
                  for (16 == P ? (V = 3 + k2(n2, z2, 3), z2 += 2, R = G[J2 - 1]) : 17 == P ? (V = 3 + k2(n2, z2, 7), z2 += 3) : 18 == P && (V = 11 + k2(n2, z2, 127), z2 += 7); V--; ) G[J2++] = R;
                }
              }
              var W2 = G.subarray(0, q), X = G.subarray(q);
              F2 = p(W2), M = p(X), U2 = b(W2, F2, 1), D2 = b(X, M, 1);
            } else E(1);
            if (z2 > S) {
              s2 && E(0);
              break;
            }
          }
          w2 && h3(A2 + 131072);
          for (var Y = (1 << F2) - 1, Z = (1 << M) - 1, $2 = z2; ; $2 = z2) {
            var _ = (R = U2[m2(n2, z2) & Y]) >> 4;
            if ((z2 += 15 & R) > S) {
              s2 && E(0);
              break;
            }
            if (R || E(2), _ < 256) f2[A2++] = _;
            else {
              if (256 == _) {
                $2 = z2, U2 = null;
                break;
              }
              var rr2 = _ - 254;
              if (_ > 264) {
                var nr2 = e[J2 = _ - 257];
                rr2 = k2(n2, z2, (1 << nr2) - 1) + v[J2], z2 += nr2;
              }
              var ar2 = D2[m2(n2, z2) & Z], er2 = ar2 >> 4;
              ar2 || E(3), z2 += 15 & ar2;
              X = u[er2];
              if (er2 > 3) {
                nr2 = i[er2];
                X += m2(n2, z2) & (1 << nr2) - 1, z2 += nr2;
              }
              if (z2 > S) {
                s2 && E(0);
                break;
              }
              w2 && h3(A2 + 131072);
              var ir2 = A2 + rr2;
              if (A2 < X) {
                var tr2 = c - X, fr2 = Math.min(X, ir2);
                for (tr2 + A2 < 0 && E(3); A2 < fr2; ++A2) f2[A2] = o2[tr2 + A2];
              }
              for (; A2 < ir2; ++A2) f2[A2] = f2[A2 - X];
            }
          }
          a2.l = U2, a2.p = $2, a2.b = A2, a2.f = T2, U2 && (T2 = 1, a2.m = F2, a2.d = D2, a2.n = M);
        } while (!T2);
        return A2 != f2.length && d2 ? (function(n3, a3, e2) {
          return (null == e2 || e2 > n3.length) && (e2 = n3.length), new r(n3.subarray(a3, e2));
        })(f2, 0, A2) : f2.subarray(0, A2);
      };
      A = new r(0);
      D = "undefined" != typeof TextDecoder && new TextDecoder();
      try {
        D.decode(A, { stream: true });
      } catch (r2) {
      }
    }
  });

  // fixed-layout.js
  var fixed_layout_exports = {};
  __export(fixed_layout_exports, {
    FixedLayout: () => FixedLayout
  });
  var parseViewport, getViewport, FixedLayout;
  var init_fixed_layout = __esm({
    "fixed-layout.js"() {
      parseViewport = (str) => str?.split(/[,;\s]/)?.filter((x3) => x3)?.map((x3) => x3.split("=").map((x4) => x4.trim()));
      getViewport = (doc, viewport) => {
        if (doc.documentElement.localName === "svg") {
          const [, , width, height] = doc.documentElement.getAttribute("viewBox")?.split(/\s/) ?? [];
          return { width, height };
        }
        const meta = parseViewport(doc.querySelector('meta[name="viewport"]')?.getAttribute("content"));
        if (meta) return Object.fromEntries(meta);
        if (typeof viewport === "string") return parseViewport(viewport);
        if (viewport?.width && viewport.height) return viewport;
        const img = doc.querySelector("img");
        if (img) return { width: img.naturalWidth, height: img.naturalHeight };
        console.warn(new Error("Missing viewport properties"));
        return { width: 1e3, height: 2e3 };
      };
      FixedLayout = class extends HTMLElement {
        static observedAttributes = ["zoom"];
        #root = this.attachShadow({ mode: "closed" });
        #observer = new ResizeObserver(() => this.#render());
        #spreads;
        #index = -1;
        defaultViewport;
        spread;
        #portrait = false;
        #left;
        #right;
        #center;
        #side;
        #zoom;
        constructor() {
          super();
          const sheet = new CSSStyleSheet();
          this.#root.adoptedStyleSheets = [sheet];
          sheet.replaceSync(`:host {
            width: 100%;
            height: 100%;
            display: flex;
            justify-content: center;
            align-items: center;
            overflow: auto;
        }`);
          this.#observer.observe(this);
        }
        attributeChangedCallback(name, _, value) {
          switch (name) {
            case "zoom":
              this.#zoom = value !== "fit-width" && value !== "fit-page" ? parseFloat(value) : value;
              this.#render();
              break;
          }
        }
        async #createFrame({ index, src: srcOption }) {
          const srcOptionIsString = typeof srcOption === "string";
          const src = srcOptionIsString ? srcOption : srcOption?.src;
          const onZoom = srcOptionIsString ? null : srcOption?.onZoom;
          const element = document.createElement("div");
          element.setAttribute("dir", "ltr");
          const iframe = document.createElement("iframe");
          element.append(iframe);
          Object.assign(iframe.style, {
            border: "0",
            display: "none",
            overflow: "hidden"
          });
          iframe.setAttribute("sandbox", "allow-same-origin allow-scripts");
          iframe.setAttribute("scrolling", "no");
          iframe.setAttribute("part", "filter");
          this.#root.append(element);
          if (!src) return { blank: true, element, iframe };
          return new Promise((resolve) => {
            iframe.addEventListener("load", () => {
              const doc = iframe.contentDocument;
              this.dispatchEvent(new CustomEvent("load", { detail: { doc, index } }));
              const { width, height } = getViewport(doc, this.defaultViewport);
              resolve({
                element,
                iframe,
                width: parseFloat(width),
                height: parseFloat(height),
                onZoom
              });
            }, { once: true });
            iframe.src = src;
          });
        }
        #render(side = this.#side) {
          if (!side) return;
          const left = this.#left ?? {};
          const right = this.#center ?? this.#right ?? {};
          const target = side === "left" ? left : right;
          const { width, height } = this.getBoundingClientRect();
          const portrait = this.spread !== "both" && this.spread !== "portrait" && height > width;
          this.#portrait = portrait;
          const blankWidth = left.width ?? right.width ?? 0;
          const blankHeight = left.height ?? right.height ?? 0;
          const scale = typeof this.#zoom === "number" && !isNaN(this.#zoom) ? this.#zoom : (this.#zoom === "fit-width" ? portrait || this.#center ? width / (target.width ?? blankWidth) : width / ((left.width ?? blankWidth) + (right.width ?? blankWidth)) : portrait || this.#center ? Math.min(
            width / (target.width ?? blankWidth),
            height / (target.height ?? blankHeight)
          ) : Math.min(
            width / ((left.width ?? blankWidth) + (right.width ?? blankWidth)),
            height / Math.max(
              left.height ?? blankHeight,
              right.height ?? blankHeight
            )
          )) || 1;
          const transform = (frame) => {
            let { element, iframe, width: width2, height: height2, blank, onZoom } = frame;
            if (!iframe) return;
            if (onZoom) onZoom({ doc: frame.iframe.contentDocument, scale });
            const iframeScale = onZoom ? scale : 1;
            Object.assign(iframe.style, {
              width: `${width2 * iframeScale}px`,
              height: `${height2 * iframeScale}px`,
              transform: onZoom ? "none" : `scale(${scale})`,
              transformOrigin: "top left",
              display: blank ? "none" : "block"
            });
            Object.assign(element.style, {
              width: `${(width2 ?? blankWidth) * scale}px`,
              height: `${(height2 ?? blankHeight) * scale}px`,
              overflow: "hidden",
              display: "block",
              flexShrink: "0",
              marginBlock: "auto"
            });
            if (portrait && frame !== target) {
              element.style.display = "none";
            }
          };
          if (this.#center) {
            transform(this.#center);
          } else {
            transform(left);
            transform(right);
          }
        }
        async #showSpread({ left, right, center, side }) {
          this.#root.replaceChildren();
          this.#left = null;
          this.#right = null;
          this.#center = null;
          if (center) {
            this.#center = await this.#createFrame(center);
            this.#side = "center";
            this.#render();
          } else {
            this.#left = await this.#createFrame(left);
            this.#right = await this.#createFrame(right);
            this.#side = this.#left.blank ? "right" : this.#right.blank ? "left" : side;
            this.#render();
          }
        }
        #goLeft() {
          if (this.#center || this.#left?.blank) return;
          if (this.#portrait && this.#left?.element?.style?.display === "none") {
            this.#side = "left";
            this.#render();
            this.#reportLocation("page");
            return true;
          }
        }
        #goRight() {
          if (this.#center || this.#right?.blank) return;
          if (this.#portrait && this.#right?.element?.style?.display === "none") {
            this.#side = "right";
            this.#render();
            this.#reportLocation("page");
            return true;
          }
        }
        open(book) {
          this.book = book;
          const { rendition } = book;
          this.spread = rendition?.spread;
          this.defaultViewport = rendition?.viewport;
          const rtl = book.dir === "rtl";
          const ltr = !rtl;
          this.rtl = rtl;
          if (rendition?.spread === "none")
            this.#spreads = book.sections.map((section) => ({ center: section }));
          else this.#spreads = book.sections.reduce((arr, section, i2) => {
            const last = arr[arr.length - 1];
            const { pageSpread } = section;
            const newSpread = () => {
              const spread = {};
              arr.push(spread);
              return spread;
            };
            if (pageSpread === "center") {
              const spread = last.center || last.left || last.right ? newSpread() : last;
              spread.center = section;
            } else if (pageSpread === "left") {
              const spread = last.center || last.left || ltr && i2 ? newSpread() : last;
              spread.left = section;
            } else if (pageSpread === "right") {
              const spread = last.center || last.right || rtl && i2 ? newSpread() : last;
              spread.right = section;
            } else if (ltr) {
              if (last.center || last.right) newSpread().left = section;
              else if (last.left || !i2) last.right = section;
              else last.left = section;
            } else {
              if (last.center || last.left) newSpread().right = section;
              else if (last.right || !i2) last.left = section;
              else last.right = section;
            }
            return arr;
          }, [{}]);
        }
        get index() {
          const spread = this.#spreads[this.#index];
          const section = spread?.center ?? (this.#side === "left" ? spread.left ?? spread.right : spread.right ?? spread.left);
          return this.book.sections.indexOf(section);
        }
        #reportLocation(reason) {
          this.dispatchEvent(new CustomEvent("relocate", { detail: { reason, range: null, index: this.index, fraction: 0, size: 1 } }));
        }
        getSpreadOf(section) {
          const spreads = this.#spreads;
          for (let index = 0; index < spreads.length; index++) {
            const { left, right, center } = spreads[index];
            if (left === section) return { index, side: "left" };
            if (right === section) return { index, side: "right" };
            if (center === section) return { index, side: "center" };
          }
        }
        async goToSpread(index, side, reason) {
          if (index < 0 || index > this.#spreads.length - 1) return;
          if (index === this.#index) {
            this.#render(side);
            return;
          }
          this.#index = index;
          const spread = this.#spreads[index];
          if (spread.center) {
            const index2 = this.book.sections.indexOf(spread.center);
            const src = await spread.center?.load?.();
            await this.#showSpread({ center: { index: index2, src } });
          } else {
            const indexL = this.book.sections.indexOf(spread.left);
            const indexR = this.book.sections.indexOf(spread.right);
            const srcL = await spread.left?.load?.();
            const srcR = await spread.right?.load?.();
            const left = { index: indexL, src: srcL };
            const right = { index: indexR, src: srcR };
            await this.#showSpread({ left, right, side });
          }
          this.#reportLocation(reason);
        }
        async select(target) {
          await this.goTo(target);
        }
        async goTo(target) {
          const { book } = this;
          const resolved = await target;
          const section = book.sections[resolved.index];
          if (!section) return;
          const { index, side } = this.getSpreadOf(section);
          await this.goToSpread(index, side);
        }
        async next() {
          const s2 = this.rtl ? this.#goLeft() : this.#goRight();
          if (!s2) return this.goToSpread(this.#index + 1, this.rtl ? "right" : "left", "page");
        }
        async prev() {
          const s2 = this.rtl ? this.#goRight() : this.#goLeft();
          if (!s2) return this.goToSpread(this.#index - 1, this.rtl ? "left" : "right", "page");
        }
        getContents() {
          return Array.from(this.#root.querySelectorAll("iframe"), (frame) => ({
            doc: frame.contentDocument
            // TODO: index, overlayer
          }));
        }
        destroy() {
          this.#observer.unobserve(this);
        }
      };
      customElements.define("foliate-fxl", FixedLayout);
    }
  });

  // paginator.js
  var paginator_exports = {};
  __export(paginator_exports, {
    Paginator: () => Paginator
  });
  var wait, debounce, lerp, easeOutQuad, animate, uncollapse, makeRange, bisectNode, SHOW_ELEMENT, SHOW_TEXT, SHOW_CDATA_SECTION, FILTER_ACCEPT, FILTER_REJECT, FILTER_SKIP, filter2, getBoundingClientRect, getVisibleRange, selectionIsBackward, setSelectionTo, getDirection, scrollModelFor, getBackground, makeMarginals, setStylesImportant, View, Paginator;
  var init_paginator = __esm({
    "paginator.js"() {
      wait = (ms2) => new Promise((resolve) => setTimeout(resolve, ms2));
      debounce = (f2, wait2, immediate) => {
        let timeout;
        return (...args) => {
          const later = () => {
            timeout = null;
            if (!immediate) f2(...args);
          };
          const callNow = immediate && !timeout;
          if (timeout) clearTimeout(timeout);
          timeout = setTimeout(later, wait2);
          if (callNow) f2(...args);
        };
      };
      lerp = (min, max, x3) => x3 * (max - min) + min;
      easeOutQuad = (x3) => 1 - (1 - x3) * (1 - x3);
      animate = (a2, b2, duration, ease, render) => new Promise((resolve) => {
        let start;
        const step = (now) => {
          if (document.hidden) {
            render(lerp(a2, b2, 1));
            return resolve();
          }
          start ??= now;
          const fraction = Math.min(1, (now - start) / duration);
          render(lerp(a2, b2, ease(fraction)));
          if (fraction < 1) requestAnimationFrame(step);
          else resolve();
        };
        if (document.hidden) {
          render(lerp(a2, b2, 1));
          return resolve();
        }
        requestAnimationFrame(step);
      });
      uncollapse = (range) => {
        if (!range?.collapsed) return range;
        const { endOffset, endContainer } = range;
        if (endContainer.nodeType === 1) {
          const node = endContainer.childNodes[endOffset];
          if (node?.nodeType === 1) return node;
          return endContainer;
        }
        if (endOffset + 1 < endContainer.length) range.setEnd(endContainer, endOffset + 1);
        else if (endOffset > 1) range.setStart(endContainer, endOffset - 1);
        else return endContainer.parentNode;
        return range;
      };
      makeRange = (doc, node, start, end = start) => {
        const range = doc.createRange();
        range.setStart(node, start);
        range.setEnd(node, end);
        return range;
      };
      bisectNode = (doc, node, cb, start = 0, end = node.nodeValue.length) => {
        if (end - start === 1) {
          const result2 = cb(makeRange(doc, node, start), makeRange(doc, node, end));
          return result2 < 0 ? start : end;
        }
        const mid = Math.floor(start + (end - start) / 2);
        const result = cb(makeRange(doc, node, start, mid), makeRange(doc, node, mid, end));
        return result < 0 ? bisectNode(doc, node, cb, start, mid) : result > 0 ? bisectNode(doc, node, cb, mid, end) : mid;
      };
      ({
        SHOW_ELEMENT,
        SHOW_TEXT,
        SHOW_CDATA_SECTION,
        FILTER_ACCEPT,
        FILTER_REJECT,
        FILTER_SKIP
      } = NodeFilter);
      filter2 = SHOW_ELEMENT | SHOW_TEXT | SHOW_CDATA_SECTION;
      getBoundingClientRect = (target) => {
        let top = Infinity, right = -Infinity, left = Infinity, bottom = -Infinity;
        for (const rect of target.getClientRects()) {
          left = Math.min(left, rect.left);
          top = Math.min(top, rect.top);
          right = Math.max(right, rect.right);
          bottom = Math.max(bottom, rect.bottom);
        }
        return new DOMRect(left, top, right - left, bottom - top);
      };
      getVisibleRange = (doc, start, end, mapRect) => {
        const acceptNode2 = (node) => {
          const name = node.localName?.toLowerCase();
          if (name === "script" || name === "style") return FILTER_REJECT;
          if (node.nodeType === 1) {
            const { left, right } = mapRect(node.getBoundingClientRect());
            if (right < start || left > end) return FILTER_REJECT;
            if (left >= start && right <= end) return FILTER_ACCEPT;
          } else {
            if (!node.nodeValue?.trim()) return FILTER_SKIP;
            const range2 = doc.createRange();
            range2.selectNodeContents(node);
            const { left, right } = mapRect(range2.getBoundingClientRect());
            if (right >= start && left <= end) return FILTER_ACCEPT;
          }
          return FILTER_SKIP;
        };
        const walker = doc.createTreeWalker(doc.body, filter2, { acceptNode: acceptNode2 });
        const nodes = [];
        for (let node = walker.nextNode(); node; node = walker.nextNode())
          nodes.push(node);
        const from = nodes[0] ?? doc.body;
        const to = nodes[nodes.length - 1] ?? from;
        const startOffset = from.nodeType === 1 ? 0 : bisectNode(doc, from, (a2, b2) => {
          const p2 = mapRect(getBoundingClientRect(a2));
          const q = mapRect(getBoundingClientRect(b2));
          if (p2.right < start && q.left > start) return 0;
          return q.left > start ? -1 : 1;
        });
        const endOffset = to.nodeType === 1 ? 0 : bisectNode(doc, to, (a2, b2) => {
          const p2 = mapRect(getBoundingClientRect(a2));
          const q = mapRect(getBoundingClientRect(b2));
          if (p2.right < end && q.left > end) return 0;
          return q.left > end ? -1 : 1;
        });
        const range = doc.createRange();
        range.setStart(from, startOffset);
        range.setEnd(to, endOffset);
        return range;
      };
      selectionIsBackward = (sel) => {
        const range = document.createRange();
        range.setStart(sel.anchorNode, sel.anchorOffset);
        range.setEnd(sel.focusNode, sel.focusOffset);
        return range.collapsed;
      };
      setSelectionTo = (target, collapse2) => {
        let range;
        if (target.startContainer) range = target.cloneRange();
        else if (target.nodeType) {
          range = document.createRange();
          range.selectNode(target);
        }
        if (range) {
          const sel = range.startContainer.ownerDocument.defaultView.getSelection();
          if (sel) {
            sel.removeAllRanges();
            if (collapse2 === -1) range.collapse(true);
            else if (collapse2 === 1) range.collapse();
            sel.addRange(range);
          }
        }
      };
      getDirection = (doc) => {
        const { defaultView } = doc;
        const { writingMode, direction } = defaultView.getComputedStyle(doc.body);
        const vertical = writingMode === "vertical-rl" || writingMode === "vertical-lr";
        const rtl = doc.body.dir === "rtl" || direction === "rtl" || doc.documentElement.dir === "rtl";
        return { vertical, rtl, writingMode };
      };
      scrollModelFor = (writingMode) => {
        switch (writingMode) {
          case "vertical-rl":
            return {
              axis: "horizontal",
              scrollProp: "scrollLeft",
              sizeProp: "width",
              rectStartProp: "right",
              directionSign: -1
            };
          case "vertical-lr":
            return {
              axis: "horizontal",
              scrollProp: "scrollLeft",
              sizeProp: "width",
              rectStartProp: "left",
              directionSign: 1
            };
          default:
            return {
              axis: "vertical",
              scrollProp: "scrollTop",
              sizeProp: "height",
              rectStartProp: "top",
              directionSign: 1
            };
        }
      };
      getBackground = (doc) => {
        const bodyStyle = doc.defaultView.getComputedStyle(doc.body);
        return bodyStyle.backgroundColor === "rgba(0, 0, 0, 0)" && bodyStyle.backgroundImage === "none" ? doc.defaultView.getComputedStyle(doc.documentElement).background : bodyStyle.background;
      };
      makeMarginals = (length, part) => Array.from({ length }, () => {
        const div = document.createElement("div");
        const child = document.createElement("div");
        div.append(child);
        child.setAttribute("part", part);
        return div;
      });
      setStylesImportant = (el, styles) => {
        const { style } = el;
        for (const [k3, v2] of Object.entries(styles)) style.setProperty(k3, v2, "important");
      };
      View = class {
        #observer = new ResizeObserver(() => this.expand());
        #element = document.createElement("div");
        #iframe = document.createElement("iframe");
        #contentRange = document.createRange();
        #overlayer;
        #vertical = false;
        #rtl = false;
        // Feature #76 WI-1b: the loaded section's scroll model (axis/props/sign),
        // mirroring Swift `FoliateScrollModel`. Defaults to the horizontal-tb model
        // (Feature #73 vertical-scroll path). Stored additively here; the windowed
        // primitives consume it in WI-3.
        #scrollModel = scrollModelFor("horizontal-tb");
        #column = true;
        #size;
        #layout = {};
        constructor({ container, onExpand }) {
          this.container = container;
          this.onExpand = onExpand;
          this.#iframe.setAttribute("part", "filter");
          this.#element.append(this.#iframe);
          Object.assign(this.#element.style, {
            boxSizing: "content-box",
            position: "relative",
            overflow: "hidden",
            flex: "0 0 auto",
            width: "100%",
            height: "100%",
            display: "flex",
            justifyContent: "center",
            alignItems: "center"
          });
          Object.assign(this.#iframe.style, {
            overflow: "hidden",
            border: "0",
            display: "none",
            width: "100%",
            height: "100%"
          });
          this.#iframe.setAttribute("sandbox", "allow-same-origin allow-scripts");
          this.#iframe.setAttribute("scrolling", "no");
        }
        get element() {
          return this.#element;
        }
        get document() {
          return this.#iframe.contentDocument;
        }
        // Feature #76 WI-1b: the loaded section's scroll model (axis/props/sign).
        // Consumed by the windowed primitives in WI-3.
        get scrollModel() {
          return this.#scrollModel;
        }
        async load(src, afterLoad, beforeRender) {
          if (typeof src !== "string") throw new Error(`${src} is not string`);
          return new Promise((resolve) => {
            this.#iframe.addEventListener("load", () => {
              const doc = this.document;
              afterLoad?.(doc);
              this.#iframe.style.display = "block";
              const { vertical, rtl, writingMode } = getDirection(doc);
              const background = getBackground(doc);
              this.#iframe.style.display = "none";
              this.#vertical = vertical;
              this.#rtl = rtl;
              this.#scrollModel = scrollModelFor(writingMode);
              this.#contentRange.selectNodeContents(doc.body);
              const layout = beforeRender?.({ vertical, rtl, background });
              this.#iframe.style.display = "block";
              this.render(layout);
              this.#observer.observe(doc.body);
              doc.fonts.ready.then(() => this.expand());
              resolve();
            }, { once: true });
            this.#iframe.src = src;
          });
        }
        render(layout) {
          if (!layout) return;
          this.#column = layout.flow !== "scrolled";
          this.#layout = layout;
          if (this.#column) this.columnize(layout);
          else this.scrolled(layout);
        }
        scrolled({ gap, columnWidth }) {
          const vertical = this.#vertical;
          const doc = this.document;
          setStylesImportant(doc.documentElement, {
            "box-sizing": "border-box",
            "padding": vertical ? `${gap}px 0` : `0 ${gap}px`,
            "column-width": "auto",
            "height": "auto",
            "width": "auto"
          });
          setStylesImportant(doc.body, {
            [vertical ? "max-height" : "max-width"]: `${columnWidth}px`,
            "margin": "auto"
          });
          this.setImageSize();
          this.expand();
        }
        columnize({ width, height, gap, columnWidth }) {
          const vertical = this.#vertical;
          this.#size = vertical ? height : width;
          const doc = this.document;
          setStylesImportant(doc.documentElement, {
            "box-sizing": "border-box",
            "column-width": `${Math.trunc(columnWidth)}px`,
            "column-gap": `${gap}px`,
            "column-fill": "auto",
            ...vertical ? { "width": `${width}px` } : { "height": `${height}px` },
            "padding": vertical ? `${gap / 2}px 0` : `0 ${gap / 2}px`,
            "overflow": "hidden",
            // force wrap long words
            "overflow-wrap": "break-word",
            // reset some potentially problematic props
            "position": "static",
            "border": "0",
            "margin": "0",
            "max-height": "none",
            "max-width": "none",
            "min-height": "none",
            "min-width": "none",
            // fix glyph clipping in WebKit
            "-webkit-line-box-contain": "block glyphs replaced"
          });
          setStylesImportant(doc.body, {
            "max-height": "none",
            "max-width": "none",
            "margin": "0"
          });
          this.setImageSize();
          this.expand();
        }
        setImageSize() {
          const { width, height, margin } = this.#layout;
          const vertical = this.#vertical;
          const doc = this.document;
          for (const el of doc.body.querySelectorAll("img, svg, video")) {
            const { maxHeight, maxWidth } = doc.defaultView.getComputedStyle(el);
            setStylesImportant(el, {
              "max-height": vertical ? maxHeight !== "none" && maxHeight !== "0px" ? maxHeight : "100%" : `${height - margin * 2}px`,
              "max-width": vertical ? `${width - margin * 2}px` : maxWidth !== "none" && maxWidth !== "0px" ? maxWidth : "100%",
              "object-fit": "contain",
              "page-break-inside": "avoid",
              "break-inside": "avoid",
              "box-sizing": "border-box"
            });
          }
        }
        expand() {
          const { documentElement } = this.document;
          if (this.#column) {
            const side = this.#vertical ? "height" : "width";
            const otherSide = this.#vertical ? "width" : "height";
            const contentRect = this.#contentRange.getBoundingClientRect();
            const rootRect = documentElement.getBoundingClientRect();
            const contentStart = this.#vertical ? 0 : this.#rtl ? rootRect.right - contentRect.right : contentRect.left - rootRect.left;
            const contentSize = contentStart + contentRect[side];
            const pageCount = Math.ceil(contentSize / this.#size);
            const expandedSize = pageCount * this.#size;
            this.#element.style.padding = "0";
            this.#iframe.style[side] = `${expandedSize}px`;
            this.#element.style[side] = `${expandedSize + this.#size * 2}px`;
            this.#iframe.style[otherSide] = "100%";
            this.#element.style[otherSide] = "100%";
            documentElement.style[side] = `${this.#size}px`;
            if (this.#overlayer) {
              this.#overlayer.element.style.margin = "0";
              this.#overlayer.element.style.left = this.#vertical ? "0" : `${this.#size}px`;
              this.#overlayer.element.style.top = this.#vertical ? `${this.#size}px` : "0";
              this.#overlayer.element.style[side] = `${expandedSize}px`;
              this.#overlayer.redraw();
            }
          } else {
            const side = this.#vertical ? "width" : "height";
            const otherSide = this.#vertical ? "height" : "width";
            const contentSize = documentElement.getBoundingClientRect()[side];
            const expandedSize = contentSize;
            const { margin } = this.#layout;
            const padding = this.#vertical ? `0 ${margin}px` : `${margin}px 0`;
            this.#element.style.padding = padding;
            this.#iframe.style[side] = `${expandedSize}px`;
            this.#element.style[side] = `${expandedSize}px`;
            this.#iframe.style[otherSide] = "100%";
            this.#element.style[otherSide] = "100%";
            if (this.#overlayer) {
              this.#overlayer.element.style.margin = padding;
              this.#overlayer.element.style.left = "0";
              this.#overlayer.element.style.top = "0";
              this.#overlayer.element.style[side] = `${expandedSize}px`;
              this.#overlayer.redraw();
            }
          }
          this.onExpand();
        }
        set overlayer(overlayer) {
          this.#overlayer = overlayer;
          this.#element.append(overlayer.element);
        }
        get overlayer() {
          return this.#overlayer;
        }
        destroy() {
          if (this.document) this.#observer.unobserve(this.document.body);
        }
      };
      Paginator = class extends HTMLElement {
        static observedAttributes = [
          "flow",
          "gap",
          "margin",
          "max-inline-size",
          "max-block-size",
          "max-column-count"
        ];
        #root = this.attachShadow({ mode: "closed" });
        #observer = new ResizeObserver(() => this.render());
        #top;
        #background;
        #container;
        #header;
        #footer;
        #view;
        // Feature #73 WI-1a: scrolled-mode windowed-rendering scaffold. The
        // `#scrolledViews` list holds the mounted window of section views (current
        // + neighbours) when `#windowedScroll` is on. The flag defaults OFF, so
        // every consumer that routes through `#mountedViews()` / `#currentView()`
        // is byte-identical to the single-`#view` path until WI-2 lights it up.
        // Paged mode never touches these (it stays the exact single-`#view` code).
        #scrolledViews = [];
        #mountingIndices = /* @__PURE__ */ new Set();
        // WI-3: in-flight mount dedup (async race guard)
        #windowGeneration = 0;
        // Gate-4 H1: bumped on navigation/teardown; stale mounts abort
        // Feature #73: windowed multi-section continuous scroll for AZW3/MOBI scroll
        // mode — ON by default. Replaces the per-section view-swap (the Bug #283
        // chapter-boundary jump) with a K-window continuous surface. Horizontal-
        // writing scrolled mode only; vertical writing + paged mode fall back to the
        // single-`#view` path. Shipped after a 2-round Codex audit (ship-as-is) +
        // flag-on device verification.
        #windowedScroll = true;
        #K = 3;
        // Feature #73 WI-2: windowed mount size (current + neighbours)
        #vertical = false;
        #rtl = false;
        #margin = 0;
        #index = -1;
        #anchor = 0;
        // anchor view to a fraction (0-1), Range, or Element
        #justAnchored = false;
        #locked = false;
        // while true, prevent any further navigation
        #styles;
        #styleMap = /* @__PURE__ */ new WeakMap();
        #mediaQuery = matchMedia("(prefers-color-scheme: dark)");
        #mediaQueryListener;
        #scrollBounds;
        #touchState;
        #touchScrolled;
        #lastVisibleRange;
        constructor() {
          super();
          this.#root.innerHTML = `<style>
        :host {
            display: block;
            container-type: size;
        }
        :host, #top {
            box-sizing: border-box;
            position: relative;
            overflow: hidden;
            width: 100%;
            height: 100%;
        }
        #top {
            --_gap: 7%;
            --_margin: 48px;
            --_max-inline-size: 720px;
            --_max-block-size: 1440px;
            --_max-column-count: 2;
            --_max-column-count-portrait: 1;
            --_max-column-count-spread: var(--_max-column-count);
            --_half-gap: calc(var(--_gap) / 2);
            --_max-width: calc(var(--_max-inline-size) * var(--_max-column-count-spread));
            --_max-height: var(--_max-block-size);
            display: grid;
            grid-template-columns:
                minmax(var(--_half-gap), 1fr)
                var(--_half-gap)
                minmax(0, calc(var(--_max-width) - var(--_gap)))
                var(--_half-gap)
                minmax(var(--_half-gap), 1fr);
            grid-template-rows:
                minmax(var(--_margin), 1fr)
                minmax(0, var(--_max-height))
                minmax(var(--_margin), 1fr);
            &.vertical {
                --_max-column-count-spread: var(--_max-column-count-portrait);
                --_max-width: var(--_max-block-size);
                --_max-height: calc(var(--_max-inline-size) * var(--_max-column-count-spread));
            }
            @container (orientation: portrait) {
                & {
                    --_max-column-count-spread: var(--_max-column-count-portrait);
                }
                &.vertical {
                    --_max-column-count-spread: var(--_max-column-count);
                }
            }
        }
        #background {
            grid-column: 1 / -1;
            grid-row: 1 / -1;
        }
        #container {
            grid-column: 2 / 5;
            grid-row: 2;
            overflow: hidden;
        }
        :host([flow="scrolled"]) #container {
            grid-column: 1 / -1;
            grid-row: 1 / -1;
            overflow: auto;
        }
        #header {
            grid-column: 3 / 4;
            grid-row: 1;
        }
        #footer {
            grid-column: 3 / 4;
            grid-row: 3;
            align-self: end;
        }
        #header, #footer {
            display: grid;
            height: var(--_margin);
        }
        :is(#header, #footer) > * {
            display: flex;
            align-items: center;
            min-width: 0;
        }
        :is(#header, #footer) > * > * {
            width: 100%;
            overflow: hidden;
            white-space: nowrap;
            text-overflow: ellipsis;
            text-align: center;
            font-size: .75em;
            opacity: .6;
        }
        </style>
        <div id="top">
            <div id="background" part="filter"></div>
            <div id="header"></div>
            <div id="container"></div>
            <div id="footer"></div>
        </div>
        `;
          this.#top = this.#root.getElementById("top");
          this.#background = this.#root.getElementById("background");
          this.#container = this.#root.getElementById("container");
          this.#header = this.#root.getElementById("header");
          this.#footer = this.#root.getElementById("footer");
          this.#observer.observe(this.#container);
          this.#container.addEventListener("scroll", () => {
            this.dispatchEvent(new Event("scroll"));
            if (this.scrolled && !this.#justAnchored) {
              this.#maybeCrossSectionBoundary();
            }
          });
          this.#container.addEventListener("scroll", debounce(() => {
            if (this.scrolled) {
              if (this.#justAnchored) this.#justAnchored = false;
              else this.#afterScroll("scroll");
            }
          }, 250));
          const opts = { passive: false };
          this.addEventListener("touchstart", this.#onTouchStart.bind(this), opts);
          this.addEventListener("touchmove", this.#onTouchMove.bind(this), opts);
          this.addEventListener("touchend", this.#onTouchEnd.bind(this));
          this.addEventListener("load", ({ detail: { doc } }) => {
            doc.addEventListener("touchstart", this.#onTouchStart.bind(this), opts);
            doc.addEventListener("touchmove", this.#onTouchMove.bind(this), opts);
            doc.addEventListener("touchend", this.#onTouchEnd.bind(this));
          });
          this.addEventListener("relocate", ({ detail }) => {
            if (detail.reason === "selection") setSelectionTo(this.#anchor, 0);
            else if (detail.reason === "navigation") {
              if (this.#anchor === 1) setSelectionTo(detail.range, 1);
              else if (typeof this.#anchor === "number")
                setSelectionTo(detail.range, -1);
              else setSelectionTo(this.#anchor, -1);
            }
          });
          const checkPointerSelection = debounce((range, sel) => {
            if (!sel.rangeCount) return;
            const selRange = sel.getRangeAt(0);
            const backward = selectionIsBackward(sel);
            if (backward && selRange.compareBoundaryPoints(Range.START_TO_START, range) < 0)
              this.prev();
            else if (!backward && selRange.compareBoundaryPoints(Range.END_TO_END, range) > 0)
              this.next();
          }, 700);
          this.addEventListener("load", ({ detail: { doc } }) => {
            let isPointerSelecting = false;
            doc.addEventListener("pointerdown", () => isPointerSelecting = true);
            doc.addEventListener("pointerup", () => isPointerSelecting = false);
            let isKeyboardSelecting = false;
            doc.addEventListener("keydown", () => isKeyboardSelecting = true);
            doc.addEventListener("keyup", () => isKeyboardSelecting = false);
            doc.addEventListener("selectionchange", () => {
              if (this.scrolled) return;
              const range = this.#lastVisibleRange;
              if (!range) return;
              const sel = doc.getSelection();
              if (!sel.rangeCount) return;
              if (isPointerSelecting && sel.type === "Range")
                checkPointerSelection(range, sel);
              else if (isKeyboardSelecting) {
                const selRange = sel.getRangeAt(0).cloneRange();
                const backward = selectionIsBackward(sel);
                if (!backward) selRange.collapse();
                this.#scrollToAnchor(selRange);
              }
            });
            doc.addEventListener("focusin", (e2) => this.scrolled ? null : (
              // NOTE: `requestAnimationFrame` is needed in WebKit
              requestAnimationFrame(() => this.#scrollToAnchor(e2.target))
            ));
          });
          this.#mediaQueryListener = () => {
            if (!this.#view) return;
            this.#background.style.background = getBackground(this.#view.document);
          };
          this.#mediaQuery.addEventListener("change", this.#mediaQueryListener);
        }
        attributeChangedCallback(name, _, value) {
          switch (name) {
            case "flow":
              this.render();
              if (this.scrolled && this.#view) this.#applyScrolledContainerAxis();
              if (this.#windowedScroll && this.scrolled && this.#view) this.#ensureWindow();
              break;
            case "gap":
            case "margin":
            case "max-block-size":
            case "max-column-count":
              this.#top.style.setProperty("--_" + name, value);
              break;
            case "max-inline-size":
              this.#top.style.setProperty("--_" + name, value);
              this.render();
              break;
          }
        }
        open(book) {
          this.bookDir = book.dir;
          this.sections = book.sections;
          book.transformTarget?.addEventListener("data", ({ detail }) => {
            if (detail.type !== "text/css") return;
            const w2 = innerWidth;
            const h3 = innerHeight;
            detail.data = Promise.resolve(detail.data).then((data) => data.replace(/(?<=[{\s;])-epub-/gi, "").replace(/(\d*\.?\d+)vw/gi, (_, d2) => parseFloat(d2) * w2 / 100 + "px").replace(/(\d*\.?\d+)vh/gi, (_, d2) => parseFloat(d2) * h3 / 100 + "px").replace(/page-break-(after|before|inside)\s*:/gi, (_, x3) => `-webkit-column-break-${x3}:`).replace(/break-(after|before|inside)\s*:\s*(avoid-)?page/gi, (_, x3, y2) => `break-${x3}: ${y2 ?? ""}column`));
          });
        }
        #createView() {
          if (this.#scrolledViews.length) {
            for (const v2 of this.#scrolledViews) {
              v2.destroy();
              if (v2.element.parentNode === this.#container) this.#container.removeChild(v2.element);
              this.sections[v2.wi73Index]?.unload?.();
            }
            this.#scrolledViews = [];
          }
          this.#mountingIndices.clear();
          this.#windowGeneration++;
          if (this.#view) {
            this.#view.destroy();
            this.#container.removeChild(this.#view.element);
          }
          this.#view = new View({
            container: this,
            onExpand: () => this.#scrollToAnchor(this.#anchor)
          });
          this.#container.append(this.#view.element);
          return this.#view;
        }
        // Feature #73 WI-1a: the mounted-view resolvers — the single seam every
        // `#view` consumer will route through. With `#windowedScroll` OFF these
        // return exactly the single `#view`, so behaviour is unchanged; WI-2 fills
        // `#scrolledViews` and WI-5 makes `#currentView()` scroll-position-aware.
        #mountedViews() {
          if (this.#windowedScroll && this.#scrolledViews.length) return this.#windowedViews();
          return this.#view ? [this.#view] : [];
        }
        #currentView() {
          return this.#view;
        }
        // Feature #73 WI-2: the windowed-mount primitives (scrolled-gated). These
        // mount NEIGHBOUR sections around the current `#view` into `#scrolledViews`
        // (in section order) so the continuous surface spans more than one section.
        // The current `#view` stays managed by `#createView`/`#display`; eviction
        // (WI-4) and swap replacement (WI-3) build on these.
        #windowRange(current, total, k3) {
          if (total <= 0 || k3 <= 0) return null;
          const size = Math.min(k3, total);
          const c = Math.min(Math.max(current, 0), total - 1);
          const half = Math.floor((size - 1) / 2);
          let lo = c - half;
          let hi = c + (size - 1 - half);
          if (lo < 0) {
            hi += -lo;
            lo = 0;
          }
          if (hi > total - 1) {
            lo -= hi - (total - 1);
            hi = total - 1;
          }
          return [Math.max(0, lo), hi];
        }
        #applyCachedStyles(doc) {
          const $$styles = this.#styleMap.get(doc);
          if (!$$styles) return;
          const [$beforeStyle, $style] = $$styles;
          const s2 = this.#styles;
          if (Array.isArray(s2)) {
            $beforeStyle.textContent = s2[0] ?? "";
            $style.textContent = s2[1] ?? "";
          } else if (s2 != null) $style.textContent = s2;
        }
        // Gate-4 round-2 M (audit): unload a section only if the CURRENT generation no
        // longer owns it — i.e. it is neither the anchor (#index) nor a mounted
        // neighbour. An index-only unload from a stale/failed mount could revoke
        // loader resources the fresh window load owns.
        #unloadIfUnowned(index) {
          if (index === this.#index) return;
          if (this.#scrolledViews.some((v2) => v2.wi73Index === index)) return;
          this.sections[index]?.unload?.();
        }
        async #mountSection(index) {
          if (!this.#canGoToIndex(index)) return null;
          if (index === this.#index) return null;
          if (this.#scrolledViews.some((v2) => v2.wi73Index === index)) return null;
          if (this.#mountingIndices.has(index)) return null;
          this.#mountingIndices.add(index);
          const gen = this.#windowGeneration;
          try {
            const src = await Promise.resolve(this.sections[index].load());
            if (gen !== this.#windowGeneration || !this.#windowedScroll || !this.scrolled) {
              this.#unloadIfUnowned(index);
              return null;
            }
            const view2 = new View({ container: this, onExpand: () => this.#onNeighbourExpand(view2) });
            view2.wi73Index = index;
            view2.wi73Height = 0;
            const ordered = [this.#view, ...this.#scrolledViews].filter((v2) => v2 && v2.element?.parentNode === this.#container).map((v2) => ({ el: v2.element, idx: v2.wi73Index ?? this.#index })).sort((a2, b2) => a2.idx - b2.idx);
            const below = ordered.filter((m3) => m3.idx < index);
            if (below.length) {
              const afterEl = below[below.length - 1].el;
              if (afterEl.nextSibling) this.#container.insertBefore(view2.element, afterEl.nextSibling);
              else this.#container.append(view2.element);
            } else if (ordered.length) {
              this.#container.insertBefore(view2.element, ordered[0].el);
            } else {
              this.#container.append(view2.element);
            }
            this.#scrolledViews.push(view2);
            this.#scrolledViews.sort((a2, b2) => a2.wi73Index - b2.wi73Index);
            const afterLoad = (doc) => {
              if (doc.head) {
                const $styleBefore = doc.createElement("style");
                doc.head.prepend($styleBefore);
                if (window.__vreaderForceVerticalRL) {
                  $styleBefore.textContent = ":root,html,body{writing-mode:vertical-rl!important;-webkit-writing-mode:vertical-rl!important}";
                  doc.documentElement?.style.setProperty("writing-mode", "vertical-rl", "important");
                  doc.body?.style.setProperty("writing-mode", "vertical-rl", "important");
                }
                const $style = doc.createElement("style");
                doc.head.append($style);
                this.#styleMap.set(doc, [$styleBefore, $style]);
                this.#applyCachedStyles(doc);
              }
            };
            try {
              await view2.load(src, afterLoad, this.#beforeRender.bind(this));
            } catch (e2) {
              view2.destroy();
              if (view2.element.parentNode === this.#container) this.#container.removeChild(view2.element);
              this.#scrolledViews = this.#scrolledViews.filter((v2) => v2 !== view2);
              this.#unloadIfUnowned(index);
              throw e2;
            }
            if (gen !== this.#windowGeneration || !this.#windowedScroll || !this.scrolled) {
              view2.destroy();
              if (view2.element.parentNode === this.#container) this.#container.removeChild(view2.element);
              this.#scrolledViews = this.#scrolledViews.filter((v2) => v2 !== view2);
              this.#unloadIfUnowned(index);
              return null;
            }
            this.dispatchEvent(new CustomEvent("load", { detail: { doc: view2.document, index } }));
            this.dispatchEvent(new CustomEvent("create-overlayer", {
              detail: {
                doc: view2.document,
                index,
                attach: (overlayer) => view2.overlayer = overlayer
              }
            }));
            return view2;
          } finally {
            this.#mountingIndices.delete(index);
          }
        }
        // Feature #76 WI-3: the active section's scroll model (axis/props/sign),
        // mirroring Swift FoliateScrollModel. The windowed primitives below read the
        // axis through these helpers instead of hardcoding scrollTop/height/top, so
        // the horizontal-writing (#73) path resolves to the IDENTICAL expressions
        // (scrollProp=scrollTop, sizeProp=height, rectStartProp=top, sign=+1) while a
        // vertical-writing section can later drive the horizontal axis. Defaults to
        // the horizontal-tb model when no view is mounted.
        get #activeScrollModel() {
          return this.#view?.scrollModel ?? scrollModelFor("horizontal-tb");
        }
        // Feature #76 WI-2: lay out scrolled-mode sections along the ACTIVE SCROLL
        // AXIS, so the windowed surface (WI-3) accumulates in the right direction.
        // Horizontal-writing (vertical scroll, axis='vertical') keeps the default
        // BLOCK stacking — no inline style is set, so the #73 path is byte-identical.
        // Vertical-writing (horizontal scroll, axis='horizontal') stacks sections in
        // a flex row so they accumulate along the horizontal axis; vertical-rl
        // (directionSign < 0, later content extends leftward) uses `row-reverse`.
        // Idempotent + reversible (a re-display with a different writing-mode resets
        // the inline style), and called from #display BEFORE the windowing gate so it
        // applies even while #ensureWindow still returns early for vertical (WI-3
        // removes that gate).
        #applyScrolledContainerAxis() {
          const m3 = this.#activeScrollModel;
          if (m3.axis === "horizontal") {
            this.#container.style.display = "flex";
            this.#container.style.flexDirection = "row";
            this.#container.style.direction = m3.directionSign < 0 ? "rtl" : "ltr";
          } else {
            this.#container.style.removeProperty("display");
            this.#container.style.removeProperty("flex-direction");
            this.#container.style.removeProperty("direction");
          }
        }
        // Logical (non-negative, reading-order) scroll offset of the container along
        // the active axis. For vertical-rl, WebKit's `scrollLeft` is negative toward
        // later content, so the sign maps it positive. horizontal-tb: == scrollTop.
        #axisScrollOffset() {
          const m3 = this.#activeScrollModel;
          const raw = this.#container[m3.scrollProp];
          return m3.directionSign < 0 ? -raw : raw;
        }
        #setAxisScrollOffset(logical) {
          const m3 = this.#activeScrollModel;
          this.#container[m3.scrollProp] = m3.directionSign < 0 ? -logical : logical;
        }
        // Element extent along the active axis. horizontal-tb: == rect.height.
        #elementAxisSize(el) {
          return Math.max(0, el.getBoundingClientRect()[this.#activeScrollModel.sizeProp]);
        }
        // Feature #76 WI-3: the container's total scroll extent + viewport size along
        // the active axis (horizontal-tb: scrollHeight / clientHeight; vertical-
        // writing: scrollWidth / clientWidth). Used by the windowed `#scrollNext`
        // remaining-room check so it works on the horizontal scroll axis too.
        #axisScrollSize() {
          return this.#container[this.#activeScrollModel.sizeProp === "width" ? "scrollWidth" : "scrollHeight"];
        }
        #axisClientSize() {
          return this.#container[this.#activeScrollModel.sizeProp === "width" ? "clientWidth" : "clientHeight"];
        }
        // Element's logical start offset within the container's scroll content along
        // the active axis (axis-aware generalization of the old #elementScrollTop).
        // horizontal-tb: rect.top - container.top + scrollTop — byte-identical.
        #elementAxisStart(el) {
          const m3 = this.#activeScrollModel;
          const rawDelta = el.getBoundingClientRect()[m3.rectStartProp] - this.#container.getBoundingClientRect()[m3.rectStartProp];
          return (m3.directionSign < 0 ? -rawDelta : rawDelta) + this.#axisScrollOffset();
        }
        // WI-6c: when a mounted neighbour's size changes after layout (fonts.ready,
        // image load, reflow), shift the axis scroll offset by the delta IF the
        // neighbour sits before the current scroll position — so visible content
        // does not jump. (#76 WI-3: axis-aware; horizontal-tb == the old scrollTop+height path.)
        #onNeighbourExpand(view2) {
          if (!this.#windowedScroll || !view2?.element) return;
          const prev = view2.wi73Height ?? 0;
          const now = this.#elementAxisSize(view2.element);
          view2.wi73Height = now;
          const delta = now - prev;
          if (delta === 0) return;
          if (this.#elementAxisStart(view2.element) < this.#axisScrollOffset()) {
            this.#setAxisScrollOffset(Math.max(0, this.#axisScrollOffset() + delta));
          }
        }
        async #ensureWindow() {
          if (!this.#windowedScroll || !this.scrolled) return;
          const range = this.#windowRange(this.#index, this.sections.length, this.#K);
          if (!range) return;
          let [lo, hi] = range;
          while (hi + 1 < this.sections.length && this.#mountedSectionHeight(hi) < this.size) {
            hi += 1;
          }
          for (let i2 = lo; i2 <= hi; i2++) {
            if (i2 === this.#index) continue;
            if (!this.#scrolledViews.some((v2) => v2.wi73Index === i2)) {
              try {
                await this.#mountSection(i2);
              } catch (e2) {
                console.warn("WI73 mount", i2, e2);
              }
            }
          }
          this.#evictOutsideWindow(lo, hi);
        }
        // Bug #325: live axis-extent of the mounted section at absolute index `i`
        // (the anchor `#view` or a neighbour in `#scrolledViews`), or Infinity when
        // not yet mounted — so the window-extension check treats an unmeasured
        // section as "tall" (don't pre-extend until it has actually measured short).
        #mountedSectionHeight(i2) {
          const v2 = i2 === this.#index ? this.#view : this.#scrolledViews.find((x3) => (x3.wi73Index ?? this.#index) === i2);
          return v2?.element ? this.#elementAxisSize(v2.element) : Infinity;
        }
        // Feature #73 WI-4: bound memory to the K-window. Unmount + unload any
        // neighbour outside [lo,hi]; the anchor `#view` (#index) is never in
        // `#scrolledViews` so it can't be evicted. Evicting a section ABOVE the
        // viewport removes content above the scroll position, shifting everything
        // up — so subtract the evicted-above heights from `scrollTop` to keep the
        // visible content stationary (FoliateScrolledWindowMath.offsetAdjustmentOnEvict).
        #evictOutsideWindow(lo, hi) {
          const keep = [];
          let scrollAdjust = 0;
          for (const v2 of this.#scrolledViews) {
            const idx = v2.wi73Index;
            if (idx >= lo && idx <= hi) {
              keep.push(v2);
              continue;
            }
            if (idx < this.#index) {
              scrollAdjust += this.#elementAxisSize(v2.element);
            }
            v2.destroy();
            if (v2.element.parentNode === this.#container) this.#container.removeChild(v2.element);
            this.sections[idx]?.unload?.();
          }
          this.#scrolledViews = keep;
          if (scrollAdjust > 0) {
            this.#setAxisScrollOffset(Math.max(0, this.#axisScrollOffset() - scrollAdjust));
          }
        }
        // Feature #73 WI-3/WI-5: resolve the CURRENT section + intra-section fraction
        // from the live scroll position over the mounted views (the anchor `#view`
        // plus its neighbours), so windowed crossing is native scroll — no swap.
        #elementScrollTop(el) {
          return this.#elementAxisStart(el);
        }
        #windowedViews() {
          return [this.#view, ...this.#scrolledViews].filter(Boolean).sort((a2, b2) => (a2.wi73Index ?? this.#index) - (b2.wi73Index ?? this.#index));
        }
        #windowedResolve() {
          const views = this.#windowedViews();
          if (!views.length) return { view: this.#view, index: this.#index, intra: 0 };
          if (this.#view && this.#view.wi73Index == null) this.#view.wi73Index = this.#index;
          const offset = this.#axisScrollOffset();
          for (const v2 of views) {
            const start = this.#elementAxisStart(v2.element);
            const size = this.#elementAxisSize(v2.element);
            if (offset < start + size - 1) {
              const idx = v2.wi73Index ?? this.#index;
              const intra = size > 0 ? Math.min(Math.max((offset - start) / size, 0), 1) : 0;
              return { view: v2, index: idx, intra };
            }
          }
          const last = views[views.length - 1];
          return { view: last, index: last.wi73Index ?? this.#index, intra: 1 };
        }
        // Feature #73 WI-6a: keep `#view` pointing at the section the viewport top is
        // in — a POINTER swap, not a DOM move (no flash). After a swap-free crossing
        // the single-`#view` getters (viewSize / pages / #getRectMapper /
        // getVisibleRange / #background / atStart / atEnd) all read the correct
        // section. The old `#view` is demoted into `#scrolledViews` (it stays mounted
        // in the container); the resolved view leaves `#scrolledViews` to become `#view`.
        #promoteCurrentView(resolved) {
          if (!resolved?.view || resolved.view === this.#view) {
            if (resolved) this.#index = resolved.index;
            return;
          }
          const old = this.#view;
          if (old) {
            if (old.wi73Index == null) old.wi73Index = this.#index;
            if (!this.#scrolledViews.includes(old)) this.#scrolledViews.push(old);
          }
          this.#scrolledViews = this.#scrolledViews.filter((v2) => v2 !== resolved.view);
          this.#view = resolved.view;
          this.#index = resolved.index;
          if (this.#view?.document) this.#background.style.background = getBackground(this.#view.document);
        }
        // Feature #73 WI-6b: `start` is container-absolute (it spans every view
        // mounted ABOVE the current one). Per-`#view` document operations need the
        // offset RELATIVE to the current view's position in the container. Flag OFF
        // (or no neighbours) → one view at offset 0 → relative == absolute.
        #viewRelativeStart() {
          if (!this.#windowedScroll || !this.#view) return this.start;
          return Math.max(0, this.#axisScrollOffset() - this.#elementScrollTop(this.#view.element));
        }
        #beforeRender({ vertical, rtl, background }) {
          this.#vertical = vertical;
          this.#rtl = rtl;
          this.#top.classList.toggle("vertical", vertical);
          this.#background.style.background = background;
          const { width, height } = this.#container.getBoundingClientRect();
          const size = vertical ? height : width;
          const style = getComputedStyle(this.#top);
          const maxInlineSize = parseFloat(style.getPropertyValue("--_max-inline-size"));
          const maxColumnCount = parseInt(style.getPropertyValue("--_max-column-count-spread"));
          const margin = parseFloat(style.getPropertyValue("--_margin"));
          this.#margin = margin;
          const g2 = parseFloat(style.getPropertyValue("--_gap")) / 100;
          const gap = -g2 / (g2 - 1) * size;
          const flow = this.getAttribute("flow");
          if (flow === "scrolled") {
            this.setAttribute("dir", vertical ? "rtl" : "ltr");
            this.#top.style.padding = "0";
            const columnWidth2 = maxInlineSize;
            this.heads = null;
            this.feet = null;
            this.#header.replaceChildren();
            this.#footer.replaceChildren();
            return { flow, margin, gap, columnWidth: columnWidth2 };
          }
          const divisor = Math.min(maxColumnCount, Math.ceil(size / maxInlineSize));
          const columnWidth = size / divisor - gap;
          this.setAttribute("dir", rtl ? "rtl" : "ltr");
          const marginalDivisor = vertical ? Math.min(2, Math.ceil(width / maxInlineSize)) : divisor;
          const marginalStyle = {
            gridTemplateColumns: `repeat(${marginalDivisor}, 1fr)`,
            gap: `${gap}px`,
            direction: this.bookDir === "rtl" ? "rtl" : "ltr"
          };
          Object.assign(this.#header.style, marginalStyle);
          Object.assign(this.#footer.style, marginalStyle);
          const heads = makeMarginals(marginalDivisor, "head");
          const feet = makeMarginals(marginalDivisor, "foot");
          this.heads = heads.map((el) => el.children[0]);
          this.feet = feet.map((el) => el.children[0]);
          this.#header.replaceChildren(...heads);
          this.#footer.replaceChildren(...feet);
          return { height, width, margin, gap, columnWidth };
        }
        render() {
          if (!this.#view) return;
          const layout = this.#beforeRender({
            vertical: this.#vertical,
            rtl: this.#rtl
          });
          for (const v2 of this.#scrolledViews) v2.render(layout);
          this.#view.render(layout);
          this.#scrollToAnchor(this.#anchor);
        }
        get scrolled() {
          return this.getAttribute("flow") === "scrolled";
        }
        get scrollProp() {
          const { scrolled } = this;
          return this.#vertical ? scrolled ? "scrollLeft" : "scrollTop" : scrolled ? "scrollTop" : "scrollLeft";
        }
        get sideProp() {
          const { scrolled } = this;
          return this.#vertical ? scrolled ? "width" : "height" : scrolled ? "height" : "width";
        }
        get size() {
          return this.#container.getBoundingClientRect()[this.sideProp];
        }
        get viewSize() {
          return this.#view.element.getBoundingClientRect()[this.sideProp];
        }
        get start() {
          return Math.abs(this.#container[this.scrollProp]);
        }
        get end() {
          return this.start + this.size;
        }
        get page() {
          return Math.floor((this.start + this.end) / 2 / this.size);
        }
        get pages() {
          return Math.round(this.viewSize / this.size);
        }
        scrollBy(dx, dy) {
          const delta = this.#vertical ? dy : dx;
          const element = this.#container;
          const { scrollProp } = this;
          const [offset, a2, b2] = this.#scrollBounds;
          const rtl = this.#rtl;
          const min = rtl ? offset - b2 : offset - a2;
          const max = rtl ? offset + a2 : offset + b2;
          element[scrollProp] = Math.max(min, Math.min(
            max,
            element[scrollProp] + delta
          ));
        }
        snap(vx, vy) {
          const velocity = this.#vertical ? vy : vx;
          const [offset, a2, b2] = this.#scrollBounds;
          const { start, end, pages, size } = this;
          const min = Math.abs(offset) - a2;
          const max = Math.abs(offset) + b2;
          const d2 = velocity * (this.#rtl ? -size : size);
          const page = Math.floor(
            Math.max(min, Math.min(max, (start + end) / 2 + (isNaN(d2) ? 0 : d2))) / size
          );
          this.#scrollToPage(page, "snap").then(() => {
            const dir = page <= 0 ? -1 : page >= pages - 1 ? 1 : null;
            if (dir) return this.#goTo({
              index: this.#adjacentIndex(dir),
              anchor: dir < 0 ? () => 1 : () => 0
            });
          });
        }
        #onTouchStart(e2) {
          const touch = e2.changedTouches[0];
          this.#touchState = {
            x: touch?.screenX,
            y: touch?.screenY,
            t: e2.timeStamp,
            vx: 0,
            xy: 0
          };
        }
        #onTouchMove(e2) {
          const state = this.#touchState;
          if (state.pinched) return;
          state.pinched = globalThis.visualViewport.scale > 1;
          if (this.scrolled || state.pinched) return;
          if (e2.touches.length > 1) {
            if (this.#touchScrolled) e2.preventDefault();
            return;
          }
          e2.preventDefault();
          const touch = e2.changedTouches[0];
          const x3 = touch.screenX, y2 = touch.screenY;
          const dx = state.x - x3, dy = state.y - y2;
          const dt2 = e2.timeStamp - state.t;
          state.x = x3;
          state.y = y2;
          state.t = e2.timeStamp;
          state.vx = dx / dt2;
          state.vy = dy / dt2;
          this.#touchScrolled = true;
          this.scrollBy(dx, dy);
        }
        #onTouchEnd() {
          this.#touchScrolled = false;
          if (this.scrolled) return;
          requestAnimationFrame(() => {
            if (globalThis.visualViewport.scale === 1)
              this.snap(this.#touchState.vx, this.#touchState.vy);
          });
        }
        // allows one to process rects as if they were LTR and horizontal
        #getRectMapper() {
          if (this.scrolled) {
            const size = this.viewSize;
            const margin = this.#margin;
            const m3 = this.#activeScrollModel;
            if (m3.axis === "horizontal") {
              return m3.directionSign < 0 ? ({ left, right }) => ({ left: size - right - margin, right: size - left - margin }) : ({ left, right }) => ({ left: left + margin, right: right + margin });
            }
            return ({ top, bottom }) => ({ left: top + margin, right: bottom + margin });
          }
          const pxSize = this.pages * this.size;
          return this.#rtl ? ({ left, right }) => ({ left: pxSize - right, right: pxSize - left }) : this.#vertical ? ({ top, bottom }) => ({ left: top, right: bottom }) : (f2) => f2;
        }
        async #scrollToRect(rect, reason) {
          if (this.scrolled) {
            let offset2 = this.#getRectMapper()(rect).left - this.#margin;
            if (this.#windowedScroll && this.#view) offset2 += this.#elementScrollTop(this.#view.element);
            return this.#scrollTo(offset2, reason);
          }
          const offset = this.#getRectMapper()(rect).left;
          return this.#scrollToPage(Math.floor(offset / this.size) + (this.#rtl ? -1 : 1), reason);
        }
        async #scrollTo(offset, reason, smooth) {
          const element = this.#container;
          const { scrollProp, size } = this;
          if (this.scrolled && this.#activeScrollModel.directionSign < 0) offset = -offset;
          if (element[scrollProp] === offset) {
            this.#scrollBounds = [offset, this.atStart ? 0 : size, this.atEnd ? 0 : size];
            this.#afterScroll(reason);
            return;
          }
          if ((reason === "snap" || smooth) && this.hasAttribute("animated")) return animate(
            element[scrollProp],
            offset,
            300,
            easeOutQuad,
            (x3) => element[scrollProp] = x3
          ).then(() => {
            this.#scrollBounds = [offset, this.atStart ? 0 : size, this.atEnd ? 0 : size];
            this.#afterScroll(reason);
          });
          else {
            element[scrollProp] = offset;
            this.#scrollBounds = [offset, this.atStart ? 0 : size, this.atEnd ? 0 : size];
            this.#afterScroll(reason);
          }
        }
        async #scrollToPage(page, reason, smooth) {
          const offset = this.size * (this.#rtl ? -page : page);
          return this.#scrollTo(offset, reason, smooth);
        }
        async scrollToAnchor(anchor, select) {
          return this.#scrollToAnchor(anchor, select ? "selection" : "navigation");
        }
        async #scrollToAnchor(anchor, reason = "anchor") {
          this.#anchor = anchor;
          const rects = uncollapse(anchor)?.getClientRects?.();
          if (rects) {
            const rect = Array.from(rects).find((r2) => r2.width > 0 && r2.height > 0) || rects[0];
            if (!rect) return;
            await this.#scrollToRect(rect, reason);
            return;
          }
          if (this.scrolled) {
            let offset = anchor * this.viewSize;
            if (this.#windowedScroll && this.#view) offset += this.#elementScrollTop(this.#view.element);
            await this.#scrollTo(offset, reason);
            return;
          }
          const { pages } = this;
          if (!pages) return;
          const textPages = pages - 2;
          const newPage = Math.round(anchor * (textPages - 1));
          await this.#scrollToPage(newPage + 1, reason);
        }
        #getVisibleRange() {
          if (this.scrolled) {
            const vStart = this.#viewRelativeStart();
            const vEnd = vStart + this.size;
            return getVisibleRange(
              this.#view.document,
              vStart + this.#margin,
              vEnd - this.#margin,
              this.#getRectMapper()
            );
          }
          const size = this.#rtl ? -this.size : this.size;
          return getVisibleRange(
            this.#view.document,
            this.start - size,
            this.end - size,
            this.#getRectMapper()
          );
        }
        #afterScroll(reason) {
          let scrolledFraction = null;
          if (this.scrolled && this.#windowedScroll) {
            const r2 = this.#windowedResolve();
            this.#promoteCurrentView(r2);
            scrolledFraction = r2.intra;
            this.#ensureWindow();
          }
          const range = this.#getVisibleRange();
          this.#lastVisibleRange = range;
          if (reason !== "selection" && reason !== "navigation" && reason !== "anchor")
            this.#anchor = range;
          else this.#justAnchored = true;
          const index = this.#index;
          const detail = { reason, range, index };
          if (this.scrolled) detail.fraction = scrolledFraction != null ? scrolledFraction : this.start / this.viewSize;
          else if (this.pages > 0) {
            const { page, pages } = this;
            this.#header.style.visibility = page > 1 ? "visible" : "hidden";
            detail.fraction = (page - 1) / (pages - 2);
            detail.size = 1 / (pages - 2);
          }
          this.dispatchEvent(new CustomEvent("relocate", { detail }));
        }
        async #display(promise) {
          const { index, src, anchor, onLoad, select } = await promise;
          this.#index = index;
          const hasFocus = this.#view?.document?.hasFocus();
          if (src) {
            const view2 = this.#createView();
            const afterLoad = (doc) => {
              if (doc.head) {
                const $styleBefore = doc.createElement("style");
                doc.head.prepend($styleBefore);
                if (window.__vreaderForceVerticalRL) {
                  $styleBefore.textContent = ":root,html,body{writing-mode:vertical-rl!important;-webkit-writing-mode:vertical-rl!important}";
                  doc.documentElement?.style.setProperty("writing-mode", "vertical-rl", "important");
                  doc.body?.style.setProperty("writing-mode", "vertical-rl", "important");
                }
                const $style = doc.createElement("style");
                doc.head.append($style);
                this.#styleMap.set(doc, [$styleBefore, $style]);
              }
              onLoad?.({ doc, index });
            };
            const beforeRender = this.#beforeRender.bind(this);
            await view2.load(src, afterLoad, beforeRender);
            this.dispatchEvent(new CustomEvent("create-overlayer", {
              detail: {
                doc: view2.document,
                index,
                attach: (overlayer) => view2.overlayer = overlayer
              }
            }));
            this.#view = view2;
          }
          await this.scrollToAnchor((typeof anchor === "function" ? anchor(this.#view.document) : anchor) ?? 0, select);
          if (hasFocus) this.focusView();
          if (this.scrolled) this.#applyScrolledContainerAxis();
          if (this.scrolled && this.#windowedScroll) this.#ensureWindow();
        }
        #canGoToIndex(index) {
          return index >= 0 && index <= this.sections.length - 1;
        }
        async #goTo({ index, anchor, select }) {
          if (index === this.#index) await this.#display({ index, anchor, select });
          else {
            const oldIndex = this.#index;
            const onLoad = (detail) => {
              this.sections[oldIndex]?.unload?.();
              this.setStyles(this.#styles);
              this.dispatchEvent(new CustomEvent("load", { detail }));
            };
            await this.#display(Promise.resolve(this.sections[index].load()).then((src) => ({ index, src, anchor, onLoad, select })).catch((e2) => {
              console.warn(e2);
              console.warn(new Error(`Failed to load section ${index}`));
              return {};
            }));
          }
        }
        async goTo(target) {
          if (this.#locked) return;
          const resolved = await target;
          if (this.#canGoToIndex(resolved.index)) return this.#goTo(resolved);
        }
        #scrollPrev(distance) {
          if (!this.#view) return true;
          if (this.scrolled) {
            if (this.#windowedScroll) {
              const offset = this.#axisScrollOffset();
              if (offset > 0) return this.#scrollTo(Math.max(0, offset - (distance ?? this.size)), null, true);
              return this.#adjacentIndex(-1) != null;
            }
            if (this.start > 0) return this.#scrollTo(
              Math.max(0, this.start - (distance ?? this.size)),
              null,
              true
            );
            return true;
          }
          if (this.atStart) return;
          const page = this.page - 1;
          return this.#scrollToPage(page, "page", true).then(() => page <= 0);
        }
        #scrollNext(distance) {
          if (!this.#view) return true;
          if (this.scrolled) {
            if (this.#windowedScroll) {
              const offset = this.#axisScrollOffset();
              const remaining = this.#axisScrollSize() - (offset + this.#axisClientSize());
              if (remaining > 2) return this.#scrollTo(offset + (distance ?? this.size), null, true);
              return this.#adjacentIndex(1) != null;
            }
            if (this.viewSize - this.end > 2) return this.#scrollTo(
              Math.min(this.viewSize, distance ? this.start + distance : this.end),
              null,
              true
            );
            return true;
          }
          if (this.atEnd) return;
          const page = this.page + 1;
          const pages = this.pages;
          return this.#scrollToPage(page, "page", true).then(() => page >= pages - 1);
        }
        get atStart() {
          return this.#adjacentIndex(-1) == null && this.page <= 1;
        }
        get atEnd() {
          return this.#adjacentIndex(1) == null && this.page >= this.pages - 2;
        }
        #adjacentIndex(dir) {
          for (let index = this.#index + dir; this.#canGoToIndex(index); index += dir)
            if (this.sections[index]?.linear !== "no") return index;
        }
        async #turnPage(dir, distance) {
          if (this.#locked) return;
          this.#locked = true;
          const prev = dir === -1;
          const shouldGo = await (prev ? this.#scrollPrev(distance) : this.#scrollNext(distance));
          if (shouldGo) await this.#goTo({
            index: this.#adjacentIndex(dir),
            anchor: prev ? () => 1 : () => 0
          });
          if (shouldGo || !this.hasAttribute("animated")) await wait(100);
          this.#locked = false;
        }
        // Bug #235 (GH #983): cross-section continuity for scrolled mode.
        // Native scrolling alone cannot leave the current section because
        // each section is rendered into a single iframe-backed #view; the
        // user hits the section edge and stops. Detect that edge DURING
        // the live scroll (called from the immediate scroll listener that
        // fires every native scroll event, ~60Hz under a fling) and feed
        // the result through the same #turnPage() pipeline that programmatic
        // next()/prev() uses — so the user gets a continuous reading flow
        // without any new chrome and without the quarter-second lag a
        // post-settle debounce would impose. The separate 250ms-debounced
        // listener still owns relocate / anchor maintenance (it calls
        // #afterScroll('scroll') so other observers see the new offset).
        //
        // Gates:
        //   * scrolled mode only — paged mode already advances sections via
        //     #scrollNext / #scrollPrev's page-bound exhaustion path.
        //   * not locked — #turnPage owns the transition lock; firing here
        //     while another transition is in flight would double-advance
        //     and drop the user's position.
        //   * #view exists — guards against firing during teardown.
        //   * adjacent section exists in the same direction — guards
        //     against scrolling past the first/last chapter.
        //
        // Re-entrancy under fling: the immediate listener fires per scroll
        // event. The first time atEnd/atStart resolves true, we call
        // #turnPage(±1), which sets #locked=true synchronously (before its
        // first await). Subsequent same-fling scroll events then short-
        // circuit on `#locked`. The new section's programmatic
        // scrollToAnchor sets #justAnchored=true, which the immediate
        // listener checks before invoking this helper, so the post-load
        // landing scroll events do not re-trigger a cross-section advance.
        //
        // Boundary epsilons mirror upstream Foliate's own asymmetric
        // thresholds so this helper does not fire one frame earlier than
        // #scrollPrev / #scrollNext would on the same input:
        //   atEnd matches #scrollNext's "viewSize - end > 2" (2px slack
        //     for sub-pixel residual after animated scrollTo).
        //   atStart matches #scrollPrev's "start > 0" (no slack — start
        //     is clamped at 0 by native scroll).
        #maybeCrossSectionBoundary() {
          if (!this.scrolled) return;
          if (this.#locked) return;
          if (!this.#view) return;
          if (this.#windowedScroll) {
            const r2 = this.#windowedResolve();
            this.#promoteCurrentView(r2);
            this.#ensureWindow();
            return;
          }
          const atEnd = this.viewSize - this.end <= 2;
          const atStart = this.start <= 0;
          if (atEnd && this.#adjacentIndex(1) != null) {
            this.#turnPage(1);
          } else if (atStart && this.#adjacentIndex(-1) != null) {
            this.#turnPage(-1);
          }
        }
        prev(distance) {
          return this.#turnPage(-1, distance);
        }
        next(distance) {
          return this.#turnPage(1, distance);
        }
        prevSection() {
          return this.goTo({ index: this.#adjacentIndex(-1) });
        }
        nextSection() {
          return this.goTo({ index: this.#adjacentIndex(1) });
        }
        firstSection() {
          const index = this.sections.findIndex((section) => section.linear !== "no");
          return this.goTo({ index });
        }
        lastSection() {
          const index = this.sections.findLastIndex((section) => section.linear !== "no");
          return this.goTo({ index });
        }
        getContents() {
          return this.#mountedViews().map((v2) => ({
            index: v2.wi73Index ?? this.#index,
            // WI-7: each mounted view carries its own section index
            overlayer: v2.overlayer,
            doc: v2.document
          }));
        }
        setStyles(styles) {
          this.#styles = styles;
          for (const view2 of this.#mountedViews()) {
            const $$styles = this.#styleMap.get(view2?.document);
            if (!$$styles) continue;
            const [$beforeStyle, $style] = $$styles;
            if (Array.isArray(styles)) {
              const [beforeStyle, style] = styles;
              $beforeStyle.textContent = beforeStyle;
              $style.textContent = style;
            } else $style.textContent = styles;
            view2?.document?.fonts?.ready?.then(() => view2.expand());
          }
          requestAnimationFrame(() => {
            if (this.#view?.document) this.#background.style.background = getBackground(this.#view.document);
          });
        }
        focusView() {
          this.#view.document.defaultView.focus();
        }
        destroy() {
          this.#observer.unobserve(this);
          for (const v2 of this.#scrolledViews) {
            v2.destroy();
            if (v2.element.parentNode === this.#container) this.#container.removeChild(v2.element);
            this.sections[v2.wi73Index]?.unload?.();
          }
          this.#scrolledViews = [];
          this.#mountingIndices.clear();
          this.#windowGeneration++;
          this.#view?.destroy();
          this.#view = null;
          this.sections[this.#index]?.unload?.();
          this.#mediaQuery.removeEventListener("change", this.#mediaQueryListener);
        }
      };
      customElements.define("foliate-paginator", Paginator);
    }
  });

  // search.js
  var search_exports = {};
  __export(search_exports, {
    search: () => search,
    searchMatcher: () => searchMatcher
  });
  var CONTEXT_LENGTH, normalizeWhitespace2, makeExcerpt, simpleSearch, segmenterSearch, search, searchMatcher;
  var init_search = __esm({
    "search.js"() {
      CONTEXT_LENGTH = 50;
      normalizeWhitespace2 = (str) => str.replace(/\s+/g, " ");
      makeExcerpt = (strs, { startIndex, startOffset, endIndex, endOffset }) => {
        const start = strs[startIndex];
        const end = strs[endIndex];
        const match = start === end ? start.slice(startOffset, endOffset) : start.slice(startOffset) + strs.slice(start + 1, end).join("") + end.slice(0, endOffset);
        const trimmedStart = normalizeWhitespace2(start.slice(0, startOffset)).trimStart();
        const trimmedEnd = normalizeWhitespace2(end.slice(endOffset)).trimEnd();
        const ellipsisPre = trimmedStart.length < CONTEXT_LENGTH ? "" : "\u2026";
        const ellipsisPost = trimmedEnd.length < CONTEXT_LENGTH ? "" : "\u2026";
        const pre = `${ellipsisPre}${trimmedStart.slice(-CONTEXT_LENGTH)}`;
        const post2 = `${trimmedEnd.slice(0, CONTEXT_LENGTH)}${ellipsisPost}`;
        return { pre, match, post: post2 };
      };
      simpleSearch = function* (strs, query, options = {}) {
        const { locales = "en", sensitivity } = options;
        const matchCase = sensitivity === "variant";
        const haystack = strs.join("");
        const lowerHaystack = matchCase ? haystack : haystack.toLocaleLowerCase(locales);
        const needle = matchCase ? query : query.toLocaleLowerCase(locales);
        const needleLength = needle.length;
        let index = -1;
        let strIndex = -1;
        let sum = 0;
        do {
          index = lowerHaystack.indexOf(needle, index + 1);
          if (index > -1) {
            while (sum <= index) sum += strs[++strIndex].length;
            const startIndex = strIndex;
            const startOffset = index - (sum - strs[strIndex].length);
            const end = index + needleLength;
            while (sum <= end) sum += strs[++strIndex].length;
            const endIndex = strIndex;
            const endOffset = end - (sum - strs[strIndex].length);
            const range = { startIndex, startOffset, endIndex, endOffset };
            yield { range, excerpt: makeExcerpt(strs, range) };
          }
        } while (index > -1);
      };
      segmenterSearch = function* (strs, query, options = {}) {
        const { locales = "en", granularity = "word", sensitivity = "base" } = options;
        let segmenter, collator;
        try {
          segmenter = new Intl.Segmenter(locales, { usage: "search", granularity });
          collator = new Intl.Collator(locales, { sensitivity });
        } catch (e2) {
          console.warn(e2);
          segmenter = new Intl.Segmenter("en", { usage: "search", granularity });
          collator = new Intl.Collator("en", { sensitivity });
        }
        const queryLength = Array.from(segmenter.segment(query)).length;
        const substrArr = [];
        let strIndex = 0;
        let segments = segmenter.segment(strs[strIndex])[Symbol.iterator]();
        main: while (strIndex < strs.length) {
          while (substrArr.length < queryLength) {
            const { done, value } = segments.next();
            if (done) {
              strIndex++;
              if (strIndex < strs.length) {
                segments = segmenter.segment(strs[strIndex])[Symbol.iterator]();
                continue;
              } else break main;
            }
            const { index, segment } = value;
            if (!/[^\p{Format}]/u.test(segment)) continue;
            if (/\s/u.test(segment)) {
              if (!/\s/u.test(substrArr[substrArr.length - 1]?.segment))
                substrArr.push({ strIndex, index, segment: " " });
              continue;
            }
            value.strIndex = strIndex;
            substrArr.push(value);
          }
          const substr = substrArr.map((x3) => x3.segment).join("");
          if (collator.compare(query, substr) === 0) {
            const endIndex = strIndex;
            const lastSeg = substrArr[substrArr.length - 1];
            const endOffset = lastSeg.index + lastSeg.segment.length;
            const startIndex = substrArr[0].strIndex;
            const startOffset = substrArr[0].index;
            const range = { startIndex, startOffset, endIndex, endOffset };
            yield { range, excerpt: makeExcerpt(strs, range) };
          }
          substrArr.shift();
        }
      };
      search = (strs, query, options) => {
        const { granularity = "grapheme", sensitivity = "base" } = options;
        if (!Intl?.Segmenter || granularity === "grapheme" && (sensitivity === "variant" || sensitivity === "accent"))
          return simpleSearch(strs, query, options);
        return segmenterSearch(strs, query, options);
      };
      searchMatcher = (textWalker2, opts) => {
        const { defaultLocale, matchCase, matchDiacritics, matchWholeWords, acceptNode: acceptNode2 } = opts;
        return function* (doc, query) {
          const iter = textWalker2(doc, function* (strs, makeRange2) {
            for (const result of search(strs, query, {
              locales: doc.body.lang || doc.documentElement.lang || defaultLocale || "en",
              granularity: matchWholeWords ? "word" : "grapheme",
              sensitivity: matchDiacritics && matchCase ? "variant" : matchDiacritics && !matchCase ? "accent" : !matchDiacritics && matchCase ? "case" : "base"
            })) {
              const { startIndex, startOffset, endIndex, endOffset } = result.range;
              result.range = makeRange2(startIndex, startOffset, endIndex, endOffset);
              yield result;
            }
          }, acceptNode2);
          for (const result of iter) yield result;
        };
      };
    }
  });

  // tts.js
  var tts_exports = {};
  __export(tts_exports, {
    TTS: () => TTS
  });
  function* getBlocks(doc) {
    let last;
    const walker = doc.createTreeWalker(doc.body, NodeFilter.SHOW_ELEMENT);
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      const name = node.tagName.toLowerCase();
      if (blockTags.has(name)) {
        if (last) {
          last.setEndBefore(node);
          if (!rangeIsEmpty(last)) yield last;
        }
        last = doc.createRange();
        last.setStart(node, 0);
      }
    }
    if (!last) {
      last = doc.createRange();
      last.setStart(doc.body.firstChild ?? doc.body, 0);
    }
    last.setEndAfter(doc.body.lastChild ?? doc.body);
    if (!rangeIsEmpty(last)) yield last;
  }
  var NS2, blockTags, getLang, getAlphabet, getSegmenter, fragmentToSSML, getFragmentWithMarks, rangeIsEmpty, ListIterator, TTS;
  var init_tts = __esm({
    "tts.js"() {
      NS2 = {
        XML: "http://www.w3.org/XML/1998/namespace",
        SSML: "http://www.w3.org/2001/10/synthesis"
      };
      blockTags = /* @__PURE__ */ new Set([
        "article",
        "aside",
        "audio",
        "blockquote",
        "caption",
        "details",
        "dialog",
        "div",
        "dl",
        "dt",
        "dd",
        "figure",
        "footer",
        "form",
        "figcaption",
        "h1",
        "h2",
        "h3",
        "h4",
        "h5",
        "h6",
        "header",
        "hgroup",
        "hr",
        "li",
        "main",
        "math",
        "nav",
        "ol",
        "p",
        "pre",
        "section",
        "tr"
      ]);
      getLang = (el) => {
        const x3 = el.lang || el?.getAttributeNS?.(NS2.XML, "lang");
        return x3 ? x3 : el.parentElement ? getLang(el.parentElement) : null;
      };
      getAlphabet = (el) => {
        const x3 = el?.getAttributeNS?.(NS2.XML, "lang");
        return x3 ? x3 : el.parentElement ? getAlphabet(el.parentElement) : null;
      };
      getSegmenter = (lang = "en", granularity = "word") => {
        const segmenter = new Intl.Segmenter(lang, { granularity });
        const granularityIsWord = granularity === "word";
        return function* (strs, makeRange2) {
          const str = strs.join("");
          let name = 0;
          let strIndex = -1;
          let sum = 0;
          for (const { index, segment, isWordLike } of segmenter.segment(str)) {
            if (granularityIsWord && !isWordLike) continue;
            while (sum <= index) sum += strs[++strIndex].length;
            const startIndex = strIndex;
            const startOffset = index - (sum - strs[strIndex].length);
            const end = index + segment.length - 1;
            if (end < str.length) while (sum <= end) sum += strs[++strIndex].length;
            const endIndex = strIndex;
            const endOffset = end - (sum - strs[strIndex].length) + 1;
            yield [
              (name++).toString(),
              makeRange2(startIndex, startOffset, endIndex, endOffset)
            ];
          }
        };
      };
      fragmentToSSML = (fragment, inherited) => {
        const ssml = document.implementation.createDocument(NS2.SSML, "speak");
        const { lang } = inherited;
        if (lang) ssml.documentElement.setAttributeNS(NS2.XML, "lang", lang);
        const convert = (node, parent, inheritedAlphabet) => {
          if (!node) return;
          if (node.nodeType === 3) return ssml.createTextNode(node.textContent);
          if (node.nodeType === 4) return ssml.createCDATASection(node.textContent);
          if (node.nodeType !== 1) return;
          let el;
          const nodeName = node.nodeName.toLowerCase();
          if (nodeName === "foliate-mark") {
            el = ssml.createElementNS(NS2.SSML, "mark");
            el.setAttribute("name", node.dataset.name);
          } else if (nodeName === "br")
            el = ssml.createElementNS(NS2.SSML, "break");
          else if (nodeName === "em" || nodeName === "strong")
            el = ssml.createElementNS(NS2.SSML, "emphasis");
          const lang2 = node.lang || node.getAttributeNS(NS2.XML, "lang");
          if (lang2) {
            if (!el) el = ssml.createElementNS(NS2.SSML, "lang");
            el.setAttributeNS(NS2.XML, "lang", lang2);
          }
          const alphabet = node.getAttributeNS(NS2.SSML, "alphabet") || inheritedAlphabet;
          if (!el) {
            const ph = node.getAttributeNS(NS2.SSML, "ph");
            if (ph) {
              el = ssml.createElementNS(NS2.SSML, "phoneme");
              if (alphabet) el.setAttribute("alphabet", alphabet);
              el.setAttribute("ph", ph);
            }
          }
          if (!el) el = parent;
          let child = node.firstChild;
          while (child) {
            const childEl = convert(child, el, alphabet);
            if (childEl && el !== childEl) el.append(childEl);
            child = child.nextSibling;
          }
          return el;
        };
        convert(fragment.firstChild, ssml.documentElement, inherited.alphabet);
        return ssml;
      };
      getFragmentWithMarks = (range, textWalker2, granularity) => {
        const lang = getLang(range.commonAncestorContainer);
        const alphabet = getAlphabet(range.commonAncestorContainer);
        const segmenter = getSegmenter(lang, granularity);
        const fragment = range.cloneContents();
        const entries = [...textWalker2(range, segmenter)];
        const fragmentEntries = [...textWalker2(fragment, segmenter)];
        for (const [name, range2] of fragmentEntries) {
          const mark = document.createElement("foliate-mark");
          mark.dataset.name = name;
          range2.insertNode(mark);
        }
        const ssml = fragmentToSSML(fragment, { lang, alphabet });
        return { entries, ssml };
      };
      rangeIsEmpty = (range) => !range.toString().trim();
      ListIterator = class {
        #arr = [];
        #iter;
        #index = -1;
        #f;
        constructor(iter, f2 = (x3) => x3) {
          this.#iter = iter;
          this.#f = f2;
        }
        current() {
          if (this.#arr[this.#index]) return this.#f(this.#arr[this.#index]);
        }
        first() {
          const newIndex = 0;
          if (this.#arr[newIndex]) {
            this.#index = newIndex;
            return this.#f(this.#arr[newIndex]);
          }
        }
        prev() {
          const newIndex = this.#index - 1;
          if (this.#arr[newIndex]) {
            this.#index = newIndex;
            return this.#f(this.#arr[newIndex]);
          }
        }
        next() {
          const newIndex = this.#index + 1;
          if (this.#arr[newIndex]) {
            this.#index = newIndex;
            return this.#f(this.#arr[newIndex]);
          }
          while (true) {
            const { done, value } = this.#iter.next();
            if (done) break;
            this.#arr.push(value);
            if (this.#arr[newIndex]) {
              this.#index = newIndex;
              return this.#f(this.#arr[newIndex]);
            }
          }
        }
        find(f2) {
          const index = this.#arr.findIndex((x3) => f2(x3));
          if (index > -1) {
            this.#index = index;
            return this.#f(this.#arr[index]);
          }
          while (true) {
            const { done, value } = this.#iter.next();
            if (done) break;
            this.#arr.push(value);
            if (f2(value)) {
              this.#index = this.#arr.length - 1;
              return this.#f(value);
            }
          }
        }
      };
      TTS = class {
        #list;
        #ranges;
        #lastMark;
        #serializer = new XMLSerializer();
        constructor(doc, textWalker2, highlight, granularity) {
          this.doc = doc;
          this.highlight = highlight;
          this.#list = new ListIterator(getBlocks(doc), (range) => {
            const { entries, ssml } = getFragmentWithMarks(range, textWalker2, granularity);
            this.#ranges = new Map(entries);
            return [ssml, range];
          });
        }
        #getMarkElement(doc, mark) {
          if (!mark) return null;
          return doc.querySelector(`mark[name="${CSS.escape(mark)}"`);
        }
        #speak(doc, getNode) {
          if (!doc) return;
          if (!getNode) return this.#serializer.serializeToString(doc);
          const ssml = document.implementation.createDocument(NS2.SSML, "speak");
          ssml.documentElement.replaceWith(ssml.importNode(doc.documentElement, true));
          let node = getNode(ssml)?.previousSibling;
          while (node) {
            const next = node.previousSibling ?? node.parentNode?.previousSibling;
            node.parentNode.removeChild(node);
            node = next;
          }
          return this.#serializer.serializeToString(ssml);
        }
        start() {
          this.#lastMark = null;
          const [doc] = this.#list.first() ?? [];
          if (!doc) return this.next();
          return this.#speak(doc, (ssml) => this.#getMarkElement(ssml, this.#lastMark));
        }
        resume() {
          const [doc] = this.#list.current() ?? [];
          if (!doc) return this.next();
          return this.#speak(doc, (ssml) => this.#getMarkElement(ssml, this.#lastMark));
        }
        prev(paused) {
          this.#lastMark = null;
          const [doc, range] = this.#list.prev() ?? [];
          if (paused && range) this.highlight(range.cloneRange());
          return this.#speak(doc);
        }
        next(paused) {
          this.#lastMark = null;
          const [doc, range] = this.#list.next() ?? [];
          if (paused && range) this.highlight(range.cloneRange());
          return this.#speak(doc);
        }
        from(range) {
          this.#lastMark = null;
          const [doc] = this.#list.find((range_) => range.compareBoundaryPoints(Range.END_TO_START, range_) <= 0);
          let mark;
          for (const [name, range_] of this.#ranges.entries())
            if (range.compareBoundaryPoints(Range.START_TO_START, range_) <= 0) {
              mark = name;
              break;
            }
          return this.#speak(doc, (ssml) => this.#getMarkElement(ssml, mark));
        }
        setMark(mark) {
          const range = this.#ranges.get(mark);
          if (range) {
            this.#lastMark = mark;
            this.highlight(range.cloneRange());
          }
        }
      };
    }
  });

  // view.js
  init_epubcfi();

  // progress.js
  var assignIDs = (toc) => {
    let id = 0;
    const assignID = (item) => {
      item.id = id++;
      if (item.subitems) for (const subitem of item.subitems) assignID(subitem);
    };
    for (const item of toc) assignID(item);
    return toc;
  };
  var flatten = (items) => items.map((item) => item.subitems?.length ? [item, flatten(item.subitems)].flat() : item).flat();
  var TOCProgress = class {
    async init({ toc, ids, splitHref, getFragment }) {
      assignIDs(toc);
      const items = flatten(toc);
      const grouped = /* @__PURE__ */ new Map();
      for (const [i2, item] of items.entries()) {
        const [id, fragment] = await splitHref(item?.href) ?? [];
        const value = { fragment, item };
        if (grouped.has(id)) grouped.get(id).items.push(value);
        else grouped.set(id, { prev: items[i2 - 1], items: [value] });
      }
      const map = /* @__PURE__ */ new Map();
      for (const [i2, id] of ids.entries()) {
        if (grouped.has(id)) map.set(id, grouped.get(id));
        else map.set(id, map.get(ids[i2 - 1]));
      }
      this.ids = ids;
      this.map = map;
      this.getFragment = getFragment;
    }
    getProgress(index, range) {
      if (!this.ids) return;
      const id = this.ids[index];
      const obj = this.map.get(id);
      if (!obj) return null;
      const { prev, items } = obj;
      if (!items) return prev;
      if (!range || items.length === 1 && !items[0].fragment) return items[0].item;
      const doc = range.startContainer.getRootNode();
      for (const [i2, { fragment }] of items.entries()) {
        const el = this.getFragment(doc, fragment);
        if (!el) continue;
        if (range.comparePoint(el, 0) > 0)
          return items[i2 - 1]?.item ?? prev;
      }
      return items[items.length - 1].item;
    }
  };
  var SectionProgress = class {
    constructor(sections, sizePerLoc, sizePerTimeUnit) {
      this.sizes = sections.map((s2) => s2.linear != "no" && s2.size > 0 ? s2.size : 0);
      this.sizePerLoc = sizePerLoc;
      this.sizePerTimeUnit = sizePerTimeUnit;
      this.sizeTotal = this.sizes.reduce((a2, b2) => a2 + b2, 0);
      this.sectionFractions = this.#getSectionFractions();
    }
    #getSectionFractions() {
      const { sizeTotal } = this;
      const results = [0];
      let sum = 0;
      for (const size of this.sizes) results.push((sum += size) / sizeTotal);
      return results;
    }
    // get progress given index of and fractions within a section
    getProgress(index, fractionInSection, pageFraction = 0) {
      const { sizes, sizePerLoc, sizePerTimeUnit, sizeTotal } = this;
      const sizeInSection = sizes[index] ?? 0;
      const sizeBefore = sizes.slice(0, index).reduce((a2, b2) => a2 + b2, 0);
      const size = sizeBefore + fractionInSection * sizeInSection;
      const nextSize = size + pageFraction * sizeInSection;
      const remainingTotal = sizeTotal - size;
      const remainingSection = (1 - fractionInSection) * sizeInSection;
      return {
        fraction: nextSize / sizeTotal,
        section: {
          current: index,
          total: sizes.length
        },
        location: {
          current: Math.floor(size / sizePerLoc),
          next: Math.floor(nextSize / sizePerLoc),
          total: Math.ceil(sizeTotal / sizePerLoc)
        },
        time: {
          section: remainingSection / sizePerTimeUnit,
          total: remainingTotal / sizePerTimeUnit
        }
      };
    }
    // the inverse of `getProgress`
    // get index of and fraction in section based on total fraction
    getSection(fraction) {
      if (fraction <= 0) return [0, 0];
      if (fraction >= 1) return [this.sizes.length - 1, 1];
      fraction = fraction + Number.EPSILON;
      const { sizeTotal } = this;
      let index = this.sectionFractions.findIndex((x3) => x3 > fraction) - 1;
      if (index < 0) return [0, 0];
      while (!this.sizes[index]) index++;
      const fractionInSection = (fraction - this.sectionFractions[index]) / (this.sizes[index] / sizeTotal);
      return [index, fractionInSection];
    }
  };

  // overlayer.js
  var createSVGElement = (tag) => document.createElementNS("http://www.w3.org/2000/svg", tag);
  var Overlayer = class {
    #svg = createSVGElement("svg");
    #map = /* @__PURE__ */ new Map();
    constructor() {
      Object.assign(this.#svg.style, {
        position: "absolute",
        top: "0",
        left: "0",
        width: "100%",
        height: "100%",
        pointerEvents: "none"
      });
    }
    get element() {
      return this.#svg;
    }
    add(key, range, draw, options) {
      if (this.#map.has(key)) this.remove(key);
      if (typeof range === "function") range = range(this.#svg.getRootNode());
      const rects = range.getClientRects();
      const element = draw(rects, options);
      this.#svg.append(element);
      this.#map.set(key, { range, draw, options, element, rects });
    }
    remove(key) {
      if (!this.#map.has(key)) return;
      this.#svg.removeChild(this.#map.get(key).element);
      this.#map.delete(key);
    }
    redraw() {
      for (const obj of this.#map.values()) {
        const { range, draw, options, element } = obj;
        this.#svg.removeChild(element);
        const rects = range.getClientRects();
        const el = draw(rects, options);
        this.#svg.append(el);
        obj.element = el;
        obj.rects = rects;
      }
    }
    hitTest({ x: x3, y: y2 }) {
      const arr = Array.from(this.#map.entries());
      for (let i2 = arr.length - 1; i2 >= 0; i2--) {
        const [key, obj] = arr[i2];
        for (const { left, top, right, bottom } of obj.rects)
          if (top <= y2 && left <= x3 && bottom > y2 && right > x3)
            return [key, obj.range];
      }
      return [];
    }
    // Bug #287 / GH #1268: tolerant variant for AZW3/Foliate highlight taps.
    // Mirrors the Swift `HighlightHitTolerance`: each annotation rect is
    // expanded per-side toward Apple's 44pt minimum touch target
    // (slop = max(0, (44 - dim) / 2), so a rect already ≥ 44pt gets none), and
    // on overlap the nearest-center rect wins. Lets a near-miss tap open the
    // highlight popover instead of falling through to a page-turn. Used as a
    // fallback ONLY after the exact `hitTest` misses, so exact behavior is
    // unchanged.
    hitTestWithTolerance({ x: x3, y: y2 }, minTarget = 44, skipPrefix = null) {
      const arr = Array.from(this.#map.entries());
      let best = null;
      for (let i2 = arr.length - 1; i2 >= 0; i2--) {
        const [key, obj] = arr[i2];
        if (skipPrefix && typeof key === "string" && key.startsWith(skipPrefix))
          continue;
        for (const { left, top, right, bottom } of obj.rects) {
          const w2 = right - left;
          const h3 = bottom - top;
          if (w2 <= 0 || h3 <= 0) continue;
          const sx = Math.max(0, (minTarget - w2) / 2);
          const sy = Math.max(0, (minTarget - h3) / 2);
          if (left - sx <= x3 && x3 <= right + sx && top - sy <= y2 && y2 <= bottom + sy) {
            const cx = (left + right) / 2;
            const cy = (top + bottom) / 2;
            const dist = (x3 - cx) * (x3 - cx) + (y2 - cy) * (y2 - cy);
            if (best === null || dist < best.dist)
              best = { key, range: obj.range, dist };
          }
        }
      }
      return best === null ? [] : [best.key, best.range];
    }
    static underline(rects, options = {}) {
      const { color = "red", width: strokeWidth = 2, writingMode } = options;
      const g2 = createSVGElement("g");
      g2.setAttribute("fill", color);
      if (writingMode === "vertical-rl" || writingMode === "vertical-lr")
        for (const { right, top, height } of rects) {
          const el = createSVGElement("rect");
          el.setAttribute("x", right - strokeWidth);
          el.setAttribute("y", top);
          el.setAttribute("height", height);
          el.setAttribute("width", strokeWidth);
          g2.append(el);
        }
      else for (const { left, bottom, width } of rects) {
        const el = createSVGElement("rect");
        el.setAttribute("x", left);
        el.setAttribute("y", bottom - strokeWidth);
        el.setAttribute("height", strokeWidth);
        el.setAttribute("width", width);
        g2.append(el);
      }
      return g2;
    }
    static strikethrough(rects, options = {}) {
      const { color = "red", width: strokeWidth = 2, writingMode } = options;
      const g2 = createSVGElement("g");
      g2.setAttribute("fill", color);
      if (writingMode === "vertical-rl" || writingMode === "vertical-lr")
        for (const { right, left, top, height } of rects) {
          const el = createSVGElement("rect");
          el.setAttribute("x", (right + left) / 2);
          el.setAttribute("y", top);
          el.setAttribute("height", height);
          el.setAttribute("width", strokeWidth);
          g2.append(el);
        }
      else for (const { left, top, bottom, width } of rects) {
        const el = createSVGElement("rect");
        el.setAttribute("x", left);
        el.setAttribute("y", (top + bottom) / 2);
        el.setAttribute("height", strokeWidth);
        el.setAttribute("width", width);
        g2.append(el);
      }
      return g2;
    }
    static squiggly(rects, options = {}) {
      const { color = "red", width: strokeWidth = 2, writingMode } = options;
      const g2 = createSVGElement("g");
      g2.setAttribute("fill", "none");
      g2.setAttribute("stroke", color);
      g2.setAttribute("stroke-width", strokeWidth);
      const block = strokeWidth * 1.5;
      if (writingMode === "vertical-rl" || writingMode === "vertical-lr")
        for (const { right, top, height } of rects) {
          const el = createSVGElement("path");
          const n2 = Math.round(height / block / 1.5);
          const inline = height / n2;
          const ls2 = Array.from(
            { length: n2 },
            (_, i2) => `l${i2 % 2 ? -block : block} ${inline}`
          ).join("");
          el.setAttribute("d", `M${right} ${top}${ls2}`);
          g2.append(el);
        }
      else for (const { left, bottom, width } of rects) {
        const el = createSVGElement("path");
        const n2 = Math.round(width / block / 1.5);
        const inline = width / n2;
        const ls2 = Array.from(
          { length: n2 },
          (_, i2) => `l${inline} ${i2 % 2 ? block : -block}`
        ).join("");
        el.setAttribute("d", `M${left} ${bottom}${ls2}`);
        g2.append(el);
      }
      return g2;
    }
    static highlight(rects, options = {}) {
      const { color = "red" } = options;
      const g2 = createSVGElement("g");
      g2.setAttribute("fill", color);
      g2.style.opacity = "var(--overlayer-highlight-opacity, .3)";
      g2.style.mixBlendMode = "var(--overlayer-highlight-blend-mode, normal)";
      for (const { left, top, height, width } of rects) {
        const el = createSVGElement("rect");
        el.setAttribute("x", left);
        el.setAttribute("y", top);
        el.setAttribute("height", height);
        el.setAttribute("width", width);
        g2.append(el);
      }
      return g2;
    }
    static outline(rects, options = {}) {
      const { color = "red", width: strokeWidth = 3, radius = 3 } = options;
      const g2 = createSVGElement("g");
      g2.setAttribute("fill", "none");
      g2.setAttribute("stroke", color);
      g2.setAttribute("stroke-width", strokeWidth);
      for (const { left, top, height, width } of rects) {
        const el = createSVGElement("rect");
        el.setAttribute("x", left);
        el.setAttribute("y", top);
        el.setAttribute("height", height);
        el.setAttribute("width", width);
        el.setAttribute("rx", radius);
        g2.append(el);
      }
      return g2;
    }
    // make an exact copy of an image in the overlay
    // one can then apply filters to the entire element, without affecting them;
    // it's a bit silly and probably better to just invert images twice
    // (though the color will be off in that case if you do heu-rotate)
    static copyImage([rect], options = {}) {
      const { src } = options;
      const image = createSVGElement("image");
      const { left, top, height, width } = rect;
      image.setAttribute("href", src);
      image.setAttribute("x", left);
      image.setAttribute("y", top);
      image.setAttribute("height", height);
      image.setAttribute("width", width);
      return image;
    }
  };

  // text-walker.js
  var walkRange = (range, walker) => {
    const nodes = [];
    for (let node = walker.currentNode; node; node = walker.nextNode()) {
      const compare = range.comparePoint(node, 0);
      if (compare === 0) nodes.push(node);
      else if (compare > 0) break;
    }
    return nodes;
  };
  var walkDocument = (_, walker) => {
    const nodes = [];
    for (let node = walker.nextNode(); node; node = walker.nextNode())
      nodes.push(node);
    return nodes;
  };
  var filter = NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_TEXT | NodeFilter.SHOW_CDATA_SECTION;
  var acceptNode = (node) => {
    if (node.nodeType === 1) {
      const name = node.tagName.toLowerCase();
      if (name === "script" || name === "style") return NodeFilter.FILTER_REJECT;
      return NodeFilter.FILTER_SKIP;
    }
    return NodeFilter.FILTER_ACCEPT;
  };
  var textWalker = function* (x3, func, filterFunc) {
    const root = x3.commonAncestorContainer ?? x3.body ?? x3;
    const walker = document.createTreeWalker(root, filter, { acceptNode: filterFunc || acceptNode });
    const walk = x3.commonAncestorContainer ? walkRange : walkDocument;
    const nodes = walk(x3, walker);
    const strs = nodes.map((node) => node.nodeValue);
    const makeRange2 = (startIndex, startOffset, endIndex, endOffset) => {
      const range = document.createRange();
      range.setStart(nodes[startIndex], startOffset);
      range.setEnd(nodes[endIndex], endOffset);
      return range;
    };
    for (const match of func(strs, makeRange2)) yield match;
  };

  // view.js
  var SEARCH_PREFIX = "foliate-search:";
  var isZip = async (file) => {
    const arr = new Uint8Array(await file.slice(0, 4).arrayBuffer());
    return arr[0] === 80 && arr[1] === 75 && arr[2] === 3 && arr[3] === 4;
  };
  var isPDF = async (file) => {
    const arr = new Uint8Array(await file.slice(0, 5).arrayBuffer());
    return arr[0] === 37 && arr[1] === 80 && arr[2] === 68 && arr[3] === 70 && arr[4] === 45;
  };
  var isCBZ = ({ name, type }) => type === "application/vnd.comicbook+zip" || name.endsWith(".cbz");
  var isFB2 = ({ name, type }) => type === "application/x-fictionbook+xml" || name.endsWith(".fb2");
  var isFBZ = ({ name, type }) => type === "application/x-zip-compressed-fb2" || name.endsWith(".fb2.zip") || name.endsWith(".fbz");
  var makeZipLoader = async (file) => {
    const { configure, ZipReader, BlobReader, TextWriter, BlobWriter } = await Promise.resolve().then(() => (init_zip(), zip_exports));
    configure({ useWebWorkers: false });
    const reader = new ZipReader(new BlobReader(file));
    const entries = await reader.getEntries();
    const map = new Map(entries.map((entry) => [entry.filename, entry]));
    const load = (f2) => (name, ...args) => map.has(name) ? f2(map.get(name), ...args) : null;
    const loadText = load((entry) => entry.getData(new TextWriter()));
    const loadBlob = load((entry, type) => entry.getData(new BlobWriter(type)));
    const getSize = (name) => map.get(name)?.uncompressedSize ?? 0;
    return { entries, loadText, loadBlob, getSize };
  };
  var getFileEntries = async (entry) => entry.isFile ? entry : (await Promise.all(Array.from(
    await new Promise((resolve, reject) => entry.createReader().readEntries((entries) => resolve(entries), (error) => reject(error))),
    getFileEntries
  ))).flat();
  var makeDirectoryLoader = async (entry) => {
    const entries = await getFileEntries(entry);
    const files = await Promise.all(
      entries.map((entry2) => new Promise((resolve, reject) => entry2.file(
        (file) => resolve([file, entry2.fullPath]),
        (error) => reject(error)
      )))
    );
    const map = new Map(files.map(([file, path]) => [path.replace(entry.fullPath + "/", ""), file]));
    const decoder2 = new TextDecoder();
    const decode = (x3) => x3 ? decoder2.decode(x3) : null;
    const getBuffer = (name) => map.get(name)?.arrayBuffer() ?? null;
    const loadText = async (name) => decode(await getBuffer(name));
    const loadBlob = (name) => map.get(name);
    const getSize = (name) => map.get(name)?.size ?? 0;
    return { loadText, loadBlob, getSize };
  };
  var ResponseError = class extends Error {
  };
  var NotFoundError = class extends Error {
  };
  var UnsupportedTypeError = class extends Error {
  };
  var fetchFile = async (url) => {
    const res = await fetch(url);
    if (!res.ok) throw new ResponseError(
      `${res.status} ${res.statusText}`,
      { cause: res }
    );
    return new File([await res.blob()], new URL(res.url).pathname);
  };
  var makeBook = async (file) => {
    if (typeof file === "string") file = await fetchFile(file);
    let book;
    if (file.isDirectory) {
      const loader = await makeDirectoryLoader(file);
      const { EPUB: EPUB2 } = await Promise.resolve().then(() => (init_epub(), epub_exports));
      book = await new EPUB2(loader).init();
    } else if (!file.size) throw new NotFoundError("File not found");
    else if (await isZip(file)) {
      const loader = await makeZipLoader(file);
      if (isCBZ(file)) {
        const { makeComicBook: makeComicBook2 } = await Promise.resolve().then(() => (init_comic_book(), comic_book_exports));
        book = makeComicBook2(loader, file);
      } else if (isFBZ(file)) {
        const { makeFB2: makeFB22 } = await Promise.resolve().then(() => (init_fb2(), fb2_exports));
        const { entries } = loader;
        const entry = entries.find((entry2) => entry2.filename.endsWith(".fb2"));
        const blob = await loader.loadBlob((entry ?? entries[0]).filename);
        book = await makeFB22(blob);
      } else {
        const { EPUB: EPUB2 } = await Promise.resolve().then(() => (init_epub(), epub_exports));
        book = await new EPUB2(loader).init();
      }
    } else if (await isPDF(file)) {
      const { makePDF: makePDF2 } = await Promise.resolve().then(() => (init_pdf(), pdf_exports));
      book = await makePDF2(file);
    } else {
      const { isMOBI: isMOBI2, MOBI: MOBI2 } = await Promise.resolve().then(() => (init_mobi(), mobi_exports));
      if (await isMOBI2(file)) {
        const fflate = await Promise.resolve().then(() => (init_fflate(), fflate_exports));
        book = await new MOBI2({ unzlib: fflate.unzlibSync }).open(file);
      } else if (isFB2(file)) {
        const { makeFB2: makeFB22 } = await Promise.resolve().then(() => (init_fb2(), fb2_exports));
        book = await makeFB22(file);
      }
    }
    if (!book) throw new UnsupportedTypeError("File type not supported");
    return book;
  };
  var CursorAutohider = class _CursorAutohider {
    #timeout;
    #el;
    #check;
    #state;
    constructor(el, check, state = {}) {
      this.#el = el;
      this.#check = check;
      this.#state = state;
      if (this.#state.hidden) this.hide();
      this.#el.addEventListener("mousemove", ({ screenX, screenY }) => {
        if (screenX === this.#state.x && screenY === this.#state.y) return;
        this.#state.x = screenX, this.#state.y = screenY;
        this.show();
        if (this.#timeout) clearTimeout(this.#timeout);
        if (check()) this.#timeout = setTimeout(this.hide.bind(this), 1e3);
      }, false);
    }
    cloneFor(el) {
      return new _CursorAutohider(el, this.#check, this.#state);
    }
    hide() {
      this.#el.style.cursor = "none";
      this.#state.hidden = true;
    }
    show() {
      this.#el.style.removeProperty("cursor");
      this.#state.hidden = false;
    }
  };
  var History = class extends EventTarget {
    #arr = [];
    #index = -1;
    pushState(x3) {
      const last = this.#arr[this.#index];
      if (last === x3 || last?.fraction && last.fraction === x3.fraction) return;
      this.#arr[++this.#index] = x3;
      this.#arr.length = this.#index + 1;
      this.dispatchEvent(new Event("index-change"));
    }
    replaceState(x3) {
      const index = this.#index;
      this.#arr[index] = x3;
    }
    back() {
      const index = this.#index;
      if (index <= 0) return;
      const detail = { state: this.#arr[index - 1] };
      this.#index = index - 1;
      this.dispatchEvent(new CustomEvent("popstate", { detail }));
      this.dispatchEvent(new Event("index-change"));
    }
    forward() {
      const index = this.#index;
      if (index >= this.#arr.length - 1) return;
      const detail = { state: this.#arr[index + 1] };
      this.#index = index + 1;
      this.dispatchEvent(new CustomEvent("popstate", { detail }));
      this.dispatchEvent(new Event("index-change"));
    }
    get canGoBack() {
      return this.#index > 0;
    }
    get canGoForward() {
      return this.#index < this.#arr.length - 1;
    }
    clear() {
      this.#arr = [];
      this.#index = -1;
    }
  };
  var languageInfo = (lang) => {
    if (!lang) return {};
    try {
      const canonical = Intl.getCanonicalLocales(lang)[0];
      const locale = new Intl.Locale(canonical);
      const isCJK = ["zh", "ja", "kr"].includes(locale.language);
      const direction = (locale.getTextInfo?.() ?? locale.textInfo)?.direction;
      return { canonical, locale, isCJK, direction };
    } catch (e2) {
      console.warn(e2);
      return {};
    }
  };
  var View2 = class extends HTMLElement {
    #root = this.attachShadow({ mode: "closed" });
    #openToken = null;
    #sectionProgress;
    #tocProgress;
    #pageProgress;
    #searchResults = /* @__PURE__ */ new Map();
    #cursorAutohider = new CursorAutohider(this, () => this.hasAttribute("autohide-cursor"));
    isFixedLayout = false;
    lastLocation;
    history = new History();
    constructor() {
      super();
      this.history.addEventListener("popstate", ({ detail }) => {
        const resolved = this.resolveNavigation(detail.state);
        this.renderer.goTo(resolved);
      });
    }
    async open(book) {
      const openToken = {};
      this.#openToken = openToken;
      if (typeof book === "string" || typeof book.arrayBuffer === "function" || book.isDirectory) book = await makeBook(book);
      if (this.#openToken !== openToken) return;
      this.book = book;
      this.language = languageInfo(book.metadata?.language);
      if (book.splitTOCHref && book.getTOCFragment) {
        const ids = book.sections.map((s2) => s2.id);
        this.#sectionProgress = new SectionProgress(book.sections, 1500, 1600);
        const splitHref = book.splitTOCHref.bind(book);
        const getFragment = book.getTOCFragment.bind(book);
        this.#tocProgress = new TOCProgress();
        await this.#tocProgress.init({
          toc: book.toc ?? [],
          ids,
          splitHref,
          getFragment
        });
        if (this.#openToken !== openToken) return;
        this.#pageProgress = new TOCProgress();
        await this.#pageProgress.init({
          toc: book.pageList ?? [],
          ids,
          splitHref,
          getFragment
        });
        if (this.#openToken !== openToken) return;
      }
      this.isFixedLayout = this.book.rendition?.layout === "pre-paginated";
      if (this.isFixedLayout) {
        await Promise.resolve().then(() => (init_fixed_layout(), fixed_layout_exports));
        if (this.#openToken !== openToken) return;
        this.renderer = document.createElement("foliate-fxl");
      } else {
        await Promise.resolve().then(() => (init_paginator(), paginator_exports));
        if (this.#openToken !== openToken) return;
        this.renderer = document.createElement("foliate-paginator");
      }
      this.renderer.setAttribute("exportparts", "head,foot,filter");
      this.renderer.addEventListener("load", (e2) => this.#onLoad(e2.detail));
      this.renderer.addEventListener("relocate", (e2) => this.#onRelocate(e2.detail));
      this.renderer.addEventListener("create-overlayer", (e2) => e2.detail.attach(this.#createOverlayer(e2.detail)));
      this.renderer.open(book);
      this.#root.append(this.renderer);
      if (book.sections.some((section) => section.mediaOverlay)) {
        const activeClass = book.media.activeClass;
        const playbackActiveClass = book.media.playbackActiveClass;
        this.mediaOverlay = book.getMediaOverlay();
        let lastActive;
        this.mediaOverlay.addEventListener("highlight", (e2) => {
          const resolved = this.resolveNavigation(e2.detail.text);
          this.renderer.goTo(resolved).then(() => {
            const { doc } = this.renderer.getContents().find((x3) => x3.index = resolved.index);
            const el = resolved.anchor(doc);
            el.classList.add(activeClass);
            if (playbackActiveClass) el.ownerDocument.documentElement.classList.add(playbackActiveClass);
            lastActive = new WeakRef(el);
          });
        });
        this.mediaOverlay.addEventListener("unhighlight", () => {
          const el = lastActive?.deref();
          if (el) {
            el.classList.remove(activeClass);
            if (playbackActiveClass) el.ownerDocument.documentElement.classList.remove(playbackActiveClass);
          }
        });
      }
    }
    close() {
      this.#openToken = null;
      this.renderer?.destroy();
      this.renderer?.remove();
      this.#sectionProgress = null;
      this.#tocProgress = null;
      this.#pageProgress = null;
      this.#searchResults = /* @__PURE__ */ new Map();
      this.lastLocation = null;
      this.history.clear();
      this.tts = null;
      this.mediaOverlay = null;
    }
    goToTextStart() {
      return this.goTo(this.book.landmarks?.find((m3) => m3.type.includes("bodymatter") || m3.type.includes("text"))?.href ?? this.book.sections.findIndex((s2) => s2.linear !== "no"));
    }
    async init({ lastLocation, showTextStart }) {
      const resolved = lastLocation ? this.resolveNavigation(lastLocation) : null;
      if (resolved) {
        await this.renderer.goTo(resolved);
        this.history.pushState(lastLocation);
      } else if (showTextStart) await this.goToTextStart();
      else {
        this.history.pushState(0);
        await this.next();
      }
    }
    #emit(name, detail, cancelable) {
      return this.dispatchEvent(new CustomEvent(name, { detail, cancelable }));
    }
    #onRelocate({ reason, range, index, fraction, size }) {
      const progress = this.#sectionProgress?.getProgress(index, fraction, size) ?? {};
      const tocItem = this.#tocProgress?.getProgress(index, range);
      const pageItem = this.#pageProgress?.getProgress(index, range);
      const cfi = this.getCFI(index, range);
      this.lastLocation = { ...progress, tocItem, pageItem, cfi, range };
      if (reason === "snap" || reason === "page" || reason === "scroll")
        this.history.replaceState(cfi);
      this.#emit("relocate", this.lastLocation);
    }
    #onLoad({ doc, index }) {
      doc.documentElement.lang ||= this.language.canonical ?? "";
      if (!this.language.isCJK)
        doc.documentElement.dir ||= this.language.direction ?? "";
      this.#handleLinks(doc, index);
      this.#cursorAutohider.cloneFor(doc.documentElement);
      this.#emit("load", { doc, index });
    }
    #handleLinks(doc, index) {
      const { book } = this;
      const section = book.sections[index];
      doc.addEventListener("click", (e2) => {
        const a2 = e2.target.closest("a[href]");
        if (!a2) return;
        e2.preventDefault();
        const href_ = a2.getAttribute("href");
        const href = section?.resolveHref?.(href_) ?? href_;
        if (book?.isExternal?.(href))
          Promise.resolve(this.#emit("external-link", { a: a2, href }, true)).then((x3) => x3 ? globalThis.open(href, "_blank") : null).catch((e3) => console.error(e3));
        else Promise.resolve(this.#emit("link", { a: a2, href }, true)).then((x3) => x3 ? this.goTo(href) : null).catch((e3) => console.error(e3));
      });
    }
    async addAnnotation(annotation, remove) {
      const { value } = annotation;
      if (value.startsWith(SEARCH_PREFIX)) {
        const cfi = value.replace(SEARCH_PREFIX, "");
        const { index: index2, anchor: anchor2 } = await this.resolveNavigation(cfi);
        const obj2 = this.#getOverlayer(index2);
        if (obj2) {
          const { overlayer, doc } = obj2;
          if (remove) {
            overlayer.remove(value);
            return;
          }
          const range = doc ? anchor2(doc) : anchor2;
          overlayer.add(value, range, Overlayer.outline);
        }
        return;
      }
      const { index, anchor } = await this.resolveNavigation(value);
      const obj = this.#getOverlayer(index);
      if (obj) {
        const { overlayer, doc } = obj;
        overlayer.remove(value);
        if (!remove) {
          const range = doc ? anchor(doc) : anchor;
          const draw = (func, opts) => overlayer.add(value, range, func, opts);
          this.#emit("draw-annotation", { draw, annotation, doc, range });
        }
      }
      const label = this.#tocProgress.getProgress(index)?.label ?? "";
      return { index, label };
    }
    deleteAnnotation(annotation) {
      return this.addAnnotation(annotation, true);
    }
    #getOverlayer(index) {
      return this.renderer.getContents().find((x3) => x3.index === index && x3.overlayer);
    }
    #createOverlayer({ doc, index }) {
      const overlayer = new Overlayer();
      doc.addEventListener("click", (e2) => {
        let [value, range] = overlayer.hitTest(e2);
        if (!value || value.startsWith(SEARCH_PREFIX)) {
          ;
          [value, range] = overlayer.hitTestWithTolerance(e2, 44, SEARCH_PREFIX);
        }
        if (value && !value.startsWith(SEARCH_PREFIX)) {
          e2.__vreaderAnnotationHit = true;
          this.#emit("show-annotation", { value, index, range });
        }
      }, true);
      const list = this.#searchResults.get(index);
      if (list) for (const item of list) this.addAnnotation(item);
      this.#emit("create-overlay", { index });
      return overlayer;
    }
    async showAnnotation(annotation) {
      const { value } = annotation;
      const resolved = await this.goTo(value);
      if (resolved) {
        const { index, anchor } = resolved;
        const { doc } = this.#getOverlayer(index);
        const range = anchor(doc);
        this.#emit("show-annotation", { value, index, range });
      }
    }
    getCFI(index, range) {
      const baseCFI = this.book.sections[index].cfi ?? fake.fromIndex(index);
      if (!range) return baseCFI;
      return joinIndir(baseCFI, fromRange(range));
    }
    resolveCFI(cfi) {
      if (this.book.resolveCFI)
        return this.book.resolveCFI(cfi);
      else {
        const parts = parse(cfi);
        const index = fake.toIndex((parts.parent ?? parts).shift());
        const anchor = (doc) => toRange(doc, parts);
        return { index, anchor };
      }
    }
    resolveNavigation(target) {
      try {
        if (typeof target === "number") return { index: target };
        if (typeof target.fraction === "number") {
          const [index, anchor] = this.#sectionProgress.getSection(target.fraction);
          return { index, anchor };
        }
        if (isCFI.test(target)) return this.resolveCFI(target);
        return this.book.resolveHref(target);
      } catch (e2) {
        console.error(e2);
        console.error(`Could not resolve target ${target}`);
      }
    }
    async goTo(target) {
      const resolved = this.resolveNavigation(target);
      try {
        await this.renderer.goTo(resolved);
        this.history.pushState(target);
        return resolved;
      } catch (e2) {
        console.error(e2);
        console.error(`Could not go to ${target}`);
      }
    }
    async goToFraction(frac) {
      const [index, anchor] = this.#sectionProgress.getSection(frac);
      await this.renderer.goTo({ index, anchor });
      this.history.pushState({ fraction: frac });
    }
    async select(target) {
      try {
        const obj = await this.resolveNavigation(target);
        await this.renderer.goTo({ ...obj, select: true });
        this.history.pushState(target);
      } catch (e2) {
        console.error(e2);
        console.error(`Could not go to ${target}`);
      }
    }
    deselect() {
      for (const { doc } of this.renderer.getContents())
        doc.defaultView.getSelection().removeAllRanges();
    }
    getSectionFractions() {
      return (this.#sectionProgress?.sectionFractions ?? []).map((x3) => x3 + Number.EPSILON);
    }
    getProgressOf(index, range) {
      const tocItem = this.#tocProgress?.getProgress(index, range);
      const pageItem = this.#pageProgress?.getProgress(index, range);
      return { tocItem, pageItem };
    }
    async getTOCItemOf(target) {
      try {
        const { index, anchor } = await this.resolveNavigation(target);
        const doc = await this.book.sections[index].createDocument();
        const frag = anchor(doc);
        const isRange = frag instanceof Range;
        const range = isRange ? frag : doc.createRange();
        if (!isRange) range.selectNodeContents(frag);
        return this.#tocProgress.getProgress(index, range);
      } catch (e2) {
        console.error(e2);
        console.error(`Could not get ${target}`);
      }
    }
    async prev(distance) {
      await this.renderer.prev(distance);
    }
    async next(distance) {
      await this.renderer.next(distance);
    }
    goLeft() {
      return this.book.dir === "rtl" ? this.next() : this.prev();
    }
    goRight() {
      return this.book.dir === "rtl" ? this.prev() : this.next();
    }
    async *#searchSection(matcher, query, index) {
      const doc = await this.book.sections[index].createDocument();
      for (const { range, excerpt } of matcher(doc, query))
        yield { cfi: this.getCFI(index, range), excerpt };
    }
    async *#searchBook(matcher, query) {
      const { sections } = this.book;
      for (const [index, { createDocument }] of sections.entries()) {
        if (!createDocument) continue;
        const doc = await createDocument();
        const subitems = Array.from(matcher(doc, query), ({ range, excerpt }) => ({ cfi: this.getCFI(index, range), excerpt }));
        const progress = (index + 1) / sections.length;
        yield { progress };
        if (subitems.length) yield { index, subitems };
      }
    }
    async *search(opts) {
      this.clearSearch();
      const { searchMatcher: searchMatcher2 } = await Promise.resolve().then(() => (init_search(), search_exports));
      const { query, index } = opts;
      const matcher = searchMatcher2(
        textWalker,
        { defaultLocale: this.language, ...opts }
      );
      const iter = index != null ? this.#searchSection(matcher, query, index) : this.#searchBook(matcher, query);
      const list = [];
      this.#searchResults.set(index, list);
      for await (const result of iter) {
        if (result.subitems) {
          const list2 = result.subitems.map(({ cfi }) => ({ value: SEARCH_PREFIX + cfi }));
          this.#searchResults.set(result.index, list2);
          for (const item of list2) this.addAnnotation(item);
          yield {
            label: this.#tocProgress.getProgress(result.index)?.label ?? "",
            subitems: result.subitems
          };
        } else {
          if (result.cfi) {
            const item = { value: SEARCH_PREFIX + result.cfi };
            list.push(item);
            this.addAnnotation(item);
          }
          yield result;
        }
      }
      yield "done";
    }
    clearSearch() {
      for (const list of this.#searchResults.values())
        for (const item of list) this.deleteAnnotation(item);
      this.#searchResults.clear();
    }
    async initTTS(granularity = "word", highlight) {
      const doc = this.renderer.getContents()[0].doc;
      if (this.tts && this.tts.doc === doc) return;
      const { TTS: TTS2 } = await Promise.resolve().then(() => (init_tts(), tts_exports));
      this.tts = new TTS2(doc, textWalker, highlight || ((range) => this.renderer.scrollToAnchor(range, true)), granularity);
    }
    startMediaOverlay() {
      const { index } = this.renderer.getContents()[0];
      return this.mediaOverlay.start(index);
    }
  };
  customElements.define("foliate-view", View2);

  // foliate-host.js
  var view = document.getElementById("view");
  function post(name, detail) {
    try {
      window.webkit?.messageHandlers?.[name]?.postMessage(detail ?? {});
    } catch (e2) {
      console.error(`[foliate-host] postMessage "${name}" failed:`, e2);
    }
  }
  function serializeRect(rect) {
    if (!rect) return null;
    return { x: rect.x, y: rect.y, width: rect.width, height: rect.height };
  }
  var BILINGUAL_BLOCK_TAGS = { p: 1, li: 1, blockquote: 1, pre: 1, dd: 1, dt: 1, h1: 1, h2: 1, h3: 1, h4: 1, h5: 1, h6: 1 };
  var BILINGUAL_BLOCK_SELECTOR = Object.keys(BILINGUAL_BLOCK_TAGS).join(",");
  function bilingualNormalizeBlockText(el) {
    return (el && el.textContent || "").replace(/\s+/g, " ").trim();
  }
  function bilingualLeafBlockElements(doc) {
    if (!doc) return [];
    const root = doc.body || doc;
    if (!root || !root.getElementsByTagName) return [];
    const all = root.getElementsByTagName("*");
    const out = [];
    for (let i2 = 0; i2 < all.length; i2++) {
      const el = all[i2];
      const tag = (el.localName || "").toLowerCase();
      if (!BILINGUAL_BLOCK_TAGS[tag]) continue;
      if (el.hasAttribute && el.hasAttribute("data-vreader-decoration")) continue;
      if (el.querySelector && el.querySelector(BILINGUAL_BLOCK_SELECTOR)) continue;
      if (!bilingualNormalizeBlockText(el)) continue;
      out.push(el);
    }
    return out;
  }
  function bilingualDocumentText(doc) {
    const texts = bilingualLeafBlockElements(doc).map(bilingualNormalizeBlockText).filter(Boolean);
    if (texts.length > 0) return texts.join("\n\n");
    return (doc?.body?.textContent ?? "").trim();
  }
  view.addEventListener("relocate", (e2) => {
    const d2 = e2.detail;
    post("relocate", {
      cfi: d2.cfi,
      fraction: d2.fraction,
      sectionIndex: d2.section?.current ?? 0,
      sectionTotal: d2.section?.total ?? 1,
      locationCurrent: d2.location?.current ?? 0,
      locationTotal: d2.location?.total ?? 1,
      tocLabel: d2.tocItem?.label ?? null,
      tocHref: d2.tocItem?.href ?? null,
      timeSection: d2.time?.section ?? null,
      timeTotal: d2.time?.total ?? null
    });
  });
  view.addEventListener("load", (e2) => {
    post("section-load", {
      index: e2.detail.index
    });
  });
  view.addEventListener("create-overlay", (e2) => {
    post("create-overlay", {
      index: e2.detail.index
    });
  });
  view.addEventListener("draw-annotation", (e2) => {
    const { draw, annotation, doc, range } = e2.detail;
    const value = annotation.value;
    const color = annotation.color || "yellow";
    draw(Overlayer.highlight, { color });
  });
  view.addEventListener("show-annotation", (e2) => {
    post("annotation-show", {
      value: e2.detail.value,
      index: e2.detail.index
    });
  });
  view.addEventListener("external-link", (e2) => {
    e2.preventDefault();
    post("external-link", { href: e2.detail.href });
  });
  {
    let selectionTimeout = null;
    const handleSelection = (sourceDoc) => {
      clearTimeout(selectionTimeout);
      selectionTimeout = setTimeout(() => {
        const contents = view.renderer?.getContents?.();
        if (!contents?.length) return;
        const hasLiveSel = (c) => {
          const s2 = c?.doc?.getSelection?.();
          return s2 && !s2.isCollapsed && s2.rangeCount;
        };
        let owner = sourceDoc ? contents.find((c) => c.doc === sourceDoc) : null;
        if (!owner || !hasLiveSel(owner)) owner = contents.find(hasLiveSel);
        if (!owner) {
          post("selection", { collapsed: true });
          return;
        }
        const { doc, index } = owner;
        const sel = doc.getSelection();
        if (!sel || sel.isCollapsed || !sel.rangeCount) {
          post("selection", { collapsed: true });
          return;
        }
        const range = sel.getRangeAt(0);
        const text = sel.toString();
        if (!text.trim()) return;
        const cfi = view.getCFI(index, range);
        const rect = range.getBoundingClientRect();
        post("selection", {
          collapsed: false,
          text,
          cfi,
          index,
          rect: serializeRect(rect)
        });
      }, 300);
    };
    view.addEventListener("load", (e2) => {
      const doc = e2.detail.doc;
      doc.addEventListener("selectionchange", () => handleSelection(doc));
    });
  }
  view.addEventListener("load", (e2) => {
    const doc = e2.detail.doc;
    doc.addEventListener("click", (event) => {
      if (event.__vreaderAnnotationHit) return;
      if (event.target.closest("a[href]")) return;
      const sel = doc.getSelection();
      if (sel && !sel.isCollapsed) return;
      const x3 = typeof event.clientX === "number" ? event.clientX : null;
      if (x3 === null || !isFinite(x3)) {
        post("tap", {});
        return;
      }
      const mapped = mapTapToHostViewport(doc, x3);
      if (!mapped) {
        post("tap", {});
        return;
      }
      post("tap", { x: mapped.x, w: mapped.w });
    });
  });
  function mapTapToHostViewport(doc, clientX) {
    try {
      const docWin = doc.defaultView;
      const frameEl = docWin && docWin.frameElement;
      if (!frameEl) {
        const w2 = doc.documentElement?.clientWidth || docWin && docWin.innerWidth || 0;
        if (!isFinite(w2) || w2 <= 0) return null;
        return { x: clientX, w: w2 };
      }
      const frameLeft = frameEl.getBoundingClientRect().left;
      const hostWin = frameEl.ownerDocument && frameEl.ownerDocument.defaultView;
      const hostW = hostWin && hostWin.innerWidth;
      if (!isFinite(frameLeft) || !isFinite(hostW) || hostW <= 0) return null;
      return { x: clientX + frameLeft, w: hostW };
    } catch (e2) {
      return null;
    }
  }
  var bookReady = false;
  var currentBook = null;
  var checkedSectionSource = null;
  window.readerAPI = {
    // Open a book from URL (fetched by Foliate-js)
    async open(url) {
      const checkedSource = { book: null, ready: false };
      checkedSectionSource = checkedSource;
      try {
        await view.open(url);
        if (checkedSectionSource !== checkedSource) return;
        bookReady = true;
        currentBook = view.book;
        const meta = currentBook.metadata ?? {};
        const toc = currentBook.toc ?? [];
        post("book-ready", {
          title: meta.title ?? "",
          author: typeof meta.author === "string" ? meta.author : meta.author?.join?.(", ") ?? "",
          language: meta.language ?? "",
          toc: serializeTOC(toc),
          sections: currentBook.sections?.length ?? 0,
          layout: currentBook.rendition?.layout ?? "reflowable"
        });
        checkedSource.book = currentBook;
        checkedSource.ready = true;
      } catch (e2) {
        if (checkedSectionSource !== checkedSource) return;
        post("error", {
          message: e2.message ?? String(e2),
          type: e2.constructor?.name ?? "Error"
        });
      }
    },
    // Initialize with saved position
    init(opts) {
      if (!opts) return view.init({});
      if (opts.cfi) return view.init({ lastLocation: opts.cfi });
      if (opts.fraction != null) return view.goToFraction(opts.fraction);
      return view.init({});
    },
    // Navigation
    next() {
      view.next();
    },
    prev() {
      view.prev();
    },
    goLeft() {
      view.goLeft();
    },
    goRight() {
      view.goRight();
    },
    goTo(target) {
      view.goTo(target);
    },
    goToFraction(f2) {
      view.goToFraction(f2);
    },
    // Annotations
    addAnnotation(annotation) {
      view.addAnnotation(annotation);
    },
    deleteAnnotation(annotation) {
      view.deleteAnnotation(annotation);
    },
    clearSelection() {
      for (const content of view.renderer?.getContents?.() ?? []) {
        content.doc?.getSelection?.()?.removeAllRanges();
      }
    },
    showAnnotation(annotation) {
      view.showAnnotation(annotation);
    },
    // Selection
    deselect() {
      view.deselect();
    },
    // Search (async generator → posts results)
    async search(opts) {
      try {
        for await (const result of view.search(opts)) {
          if (result === "done") {
            post("search-done", {});
            break;
          }
          if (result.progress != null) {
            post("search-progress", { progress: result.progress });
          } else {
            post("search-result", result);
          }
        }
      } catch (e2) {
        post("error", { message: `Search failed: ${e2.message}` });
      }
    },
    clearSearch() {
      view.clearSearch();
    },
    // TTS
    async initTTS(granularity) {
      view.initTTS(granularity ?? "word", (range) => {
        view.renderer.scrollToAnchor(range);
      });
    },
    tts: {
      start() {
        const ssml = view.tts?.start?.();
        if (ssml) post("tts-ssml", { ssml });
        return ssml;
      },
      next() {
        const ssml = view.tts?.next?.();
        if (ssml) post("tts-ssml", { ssml });
        return ssml;
      },
      prev() {
        const ssml = view.tts?.prev?.();
        if (ssml) post("tts-ssml", { ssml });
        return ssml;
      },
      setMark(mark) {
        view.tts?.setMark?.(mark);
      }
    },
    // Theme / Layout
    setStyles(css) {
      view.renderer?.setStyles?.(css);
    },
    setLayout(opts) {
      const r2 = view.renderer;
      if (!r2) return;
      if (opts.flow) r2.setAttribute("flow", opts.flow);
      if (opts.margin != null) r2.setAttribute("margin", String(opts.margin));
      if (opts.gap != null) r2.setAttribute("gap", String(opts.gap));
      if (opts.maxInlineSize != null) r2.setAttribute("max-inline-size", String(opts.maxInlineSize));
      if (opts.maxBlockSize != null) r2.setAttribute("max-block-size", String(opts.maxBlockSize));
      if (opts.maxColumnCount != null) r2.setAttribute("max-column-count", String(opts.maxColumnCount));
    },
    // Feature #57: whole-book plain-text extraction for TTS.
    // Walks `currentBook.sections` (the same pattern view.search()'s
    // `#searchBook` uses), builds an off-screen Document per section
    // via `createDocument()`, and concatenates the body text. Runs on
    // the host page where `currentBook` is in scope — no shadow-root
    // or iframe traversal. Returns a Promise<string> that
    // evaluateJavaScript is expected to resolve to a Swift String.
    // A section that fails to parse is skipped (partial text is
    // better than no TTS); a book with no sections returns ''.
    async extractPlainText() {
      if (!bookReady || !currentBook?.sections) return "";
      const parts = [];
      for (const section of currentBook.sections) {
        if (typeof section.createDocument !== "function") continue;
        try {
          const doc = await section.createDocument();
          const text = (doc?.body?.textContent ?? "").trim();
          if (text) parts.push(text);
        } catch (e2) {
          console.warn("[foliate-host] extractPlainText section failed:", e2);
        }
      }
      return parts.join("\n\n");
    },
    // Feature #56 WI-11: per-section ordered identifiers for the
    // bilingual translation cache. The unit identifier is the
    // section's index (stringified). A stable index per render is
    // sufficient — Foliate's `view.book.sections` ordering matches
    // the rendered section order; the cache row is keyed by the
    // book's fingerprintKey + this index + the prompt version, so a
    // book reopen looks up the same cached chapter translations.
    async bilingualSectionIDs() {
      if (!bookReady || !currentBook?.sections) return [];
      const ids = [];
      for (let i2 = 0; i2 < currentBook.sections.length; i2++) {
        const s2 = currentBook.sections[i2];
        if (typeof s2?.createDocument !== "function") continue;
        ids.push(String(i2));
      }
      return ids;
    },
    // Feature #56 WI-11: per-section source text for the bilingual
    // translation pipeline. Mirrors `extractPlainText`'s
    // `createDocument()` walk but for a single section, so the
    // `FoliateChapterTextProvider` actor can fetch one unit at a
    // time without re-walking the whole book.
    //
    // `unitID` is the stringified section index (matches what
    // `bilingualSectionIDs` returns). Returns '' on any failure
    // (missing section, parse error, empty body) — translation is
    // a decoration, partial text is the right failure mode.
    async bilingualSectionText(unitID) {
      if (!bookReady || !currentBook?.sections) return "";
      const idx = parseInt(unitID, 10);
      if (isNaN(idx) || idx < 0 || idx >= currentBook.sections.length) {
        return "";
      }
      const s2 = currentBook.sections[idx];
      if (typeof s2?.createDocument !== "function") return "";
      try {
        const doc = await s2.createDocument();
        const root = doc?.body || doc;
        if (!doc || doc.nodeType !== 9 || typeof root?.getElementsByTagName !== "function" || doc.querySelector?.("parsererror")) return "";
        return bilingualDocumentText(doc);
      } catch (e2) {
        console.warn("[foliate-host] bilingualSectionText section failed:", e2);
        return "";
      }
    },
    // Checked opt-in: success includes a genuinely empty/image-only section.
    // Keep the existing String facade and its degraded translation behavior.
    async bilingualSectionTextResult(unitID) {
      const source = checkedSectionSource;
      const book = currentBook;
      if (!source?.ready || source.book !== book || !bookReady || !book?.sections) {
        return { status: "failure", reason: "notReady" };
      }
      const idx = parseInt(unitID, 10);
      if (isNaN(idx) || idx < 0 || idx >= book.sections.length) {
        return { status: "failure", reason: "unknownSection" };
      }
      const section = book.sections[idx];
      if (typeof section?.createDocument !== "function") {
        return { status: "failure", reason: "unknownSection" };
      }
      try {
        const doc = await section.createDocument();
        if (checkedSectionSource !== source || !bookReady || currentBook !== book || book.sections[idx] !== section) {
          return { status: "failure", reason: "sourceChanged" };
        }
        const root = doc?.body || doc;
        if (!doc || doc.nodeType !== 9 || typeof root?.getElementsByTagName !== "function" || doc.querySelector?.("parsererror")) {
          return { status: "failure", reason: "invalidDocument" };
        }
        return { status: "success", text: bilingualDocumentText(doc) };
      } catch (e2) {
        console.warn("[foliate-host] bilingualSectionTextResult section failed:", e2);
        return { status: "failure", reason: "extractionFailed" };
      }
    },
    // Feature #56 WI-11: walk a specific section's rendered DOM,
    // stamp a stable `data-vreader-bid` attribute on each
    // translatable block (`p` / `li` / `blockquote` / `pre` / `dd`
    // / `dt` — same set the EPUB renderer enumerates), and post
    // an ordered `[{bid, text, sectionIndex}]` payload back to
    // Swift via the `bilingualEnumerate` channel.
    //
    // Gate-4 audit finding H2: in paginated mode foliate-js can
    // keep multiple section docs loaded simultaneously
    // (`view.renderer.getContents()` returns `[{doc, index}]`
    // for every retained section). Walking them all and posting
    // one flat block list would let one unit's translation map
    // spill into adjacent sections. We therefore (a) tag every
    // emitted block with its section's `index`, and (b) accept
    // an optional `targetSectionIndex` so the caller can scope
    // the enumerate to one section. When omitted, every loaded
    // section is enumerated and the Swift pipeline partitions
    // by the per-block `sectionIndex`.
    //
    // The rendered DOM lives inside the section's iframe / shadow
    // root, reachable only via `view.renderer.getContents()`. A
    // re-enumerate after inject keeps existing `data-vreader-bid`
    // values (idempotent stamp) so a section re-render does not
    // shift the cache-key mapping. Decoration siblings carrying
    // `data-vreader-decoration` are skipped so a re-enumerate
    // never stamps a translation block.
    //
    // Gate-4 audit finding M2: an existing
    // `data-vreader-bid` from third-party book HTML cannot be
    // trusted — a hostile attribute value would break the
    // attribute-selector lookup in `bilingualInject` and abort
    // the whole pass. We re-stamp any pre-existing bid whose
    // value does not match the trusted `^fb\d+$` shape so the
    // selector is always over content we wrote.
    bilingualEnumerate(targetSectionIndex) {
      const reqIdx = targetSectionIndex == null ? null : targetSectionIndex;
      try {
        const contents = view.renderer?.getContents?.();
        if (!Array.isArray(contents) || contents.length === 0) {
          post("bilingualEnumerate", {
            requestedSectionIndex: reqIdx,
            blocks: []
          });
          return;
        }
        const TRUSTED_BID = /^fb\d+$/;
        const out = [];
        for (const entry of contents) {
          const doc = entry?.doc;
          if (!doc) continue;
          const sectionIndex = typeof entry.index === "number" ? entry.index : -1;
          if (targetSectionIndex != null && sectionIndex !== targetSectionIndex) {
            continue;
          }
          let seq = doc.__vreaderBilingualSeq ?? 0;
          const els = bilingualLeafBlockElements(doc);
          for (const el of els) {
            const txt = bilingualNormalizeBlockText(el);
            let bid = el.getAttribute("data-vreader-bid");
            if (!bid || !TRUSTED_BID.test(bid)) {
              seq += 1;
              bid = "fb" + seq;
              el.setAttribute("data-vreader-bid", bid);
            }
            out.push({
              bid,
              text: txt,
              sectionIndex
            });
          }
          doc.__vreaderBilingualSeq = seq;
        }
        post("bilingualEnumerate", {
          requestedSectionIndex: reqIdx,
          blocks: out
        });
      } catch (e2) {
        console.warn("[foliate-host] bilingualEnumerate failed:", e2);
        post("bilingualEnumerate", {
          requestedSectionIndex: reqIdx,
          blocks: []
        });
      }
    },
    // Feature #56 WI-11: inject a translation `<div>` after each
    // stamped block in a specific section's DOM. `opts` is the
    // payload `FoliateBilingualJS.bilingualInjectJS` emits:
    //
    //   { translations: {bid: text, ...},
    //     decorationAttribute, blockIDAttribute, blockClassName,
    //     styleCssText,
    //     targetSectionIndex: Int | null }
    //
    // Gate-4 audit finding H2: scope the inject walk to the
    // requested section. With multiple sections loaded
    // simultaneously (paginated mode), an unscoped walk would
    // let one unit's translations leak into adjacent sections.
    // `targetSectionIndex == null` falls back to "every loaded
    // section" (the original behaviour) so a future bulk-inject
    // path stays open.
    //
    // Gate-4 audit finding M2: bid keys come from the (trusted)
    // Swift Pipeline and were stamped by `bilingualEnumerate`'s
    // re-stamping logic (any third-party value not matching
    // `^fb\d+$` is overwritten before its bid enters the
    // pipeline). Even so, we use `CSS.escape` defensively so the
    // selector is always well-formed regardless of upstream
    // contract changes.
    //
    // Idempotent: if a decoration sibling already exists for a
    // block, its `textContent` is replaced in place rather than a
    // second sibling appended.
    bilingualInject(opts) {
      try {
        const translations = opts?.translations || {};
        const DECO = opts?.decorationAttribute || "data-vreader-decoration";
        const BID = opts?.blockIDAttribute || "data-vreader-bid";
        const CLS = opts?.blockClassName || "vreader-bilingual";
        const STYLE = opts?.styleCssText || "user-select: none; -webkit-user-select: none;";
        const targetSectionIndex = opts?.targetSectionIndex;
        const TARGET_CJK = !!opts?.targetIsCJK;
        const isHeading = (el) => !!(el && /^h[1-6]$/.test((el.localName || "").toLowerCase()));
        const headingClasses = (el) => isHeading(el) ? " vreader-bilingual--heading" + (TARGET_CJK ? " vreader-bilingual--cjk" : "") : "";
        const contents = view.renderer?.getContents?.();
        if (!Array.isArray(contents) || contents.length === 0) return;
        const esc = typeof CSS !== "undefined" && CSS.escape ? CSS.escape : (s2) => String(s2).replace(/[^a-zA-Z0-9_-]/g, "\\$&");
        for (const entry of contents) {
          const doc = entry?.doc;
          if (!doc) continue;
          const sectionIndex = typeof entry.index === "number" ? entry.index : -1;
          if (targetSectionIndex != null && sectionIndex !== targetSectionIndex) {
            continue;
          }
          for (const bid in translations) {
            if (!Object.prototype.hasOwnProperty.call(translations, bid)) {
              continue;
            }
            const block = doc.querySelector(
              "[" + BID + '="' + esc(bid) + '"]'
            );
            if (!block) continue;
            const next = block.nextElementSibling;
            if (next && next.hasAttribute && next.hasAttribute(DECO) && next.classList && next.classList.contains(CLS)) {
              next.classList.remove("vreader-bilingual-loading");
              if (isHeading(block)) {
                next.classList.add("vreader-bilingual--heading");
                next.classList.toggle("vreader-bilingual--cjk", TARGET_CJK);
              } else {
                next.classList.remove("vreader-bilingual--heading");
                next.classList.remove("vreader-bilingual--cjk");
              }
              next.textContent = translations[bid];
              continue;
            }
            const div = doc.createElement("div");
            div.className = CLS + headingClasses(block);
            div.setAttribute(DECO, "");
            div.style.cssText = STYLE;
            div.textContent = translations[bid];
            if (block.parentNode) {
              block.parentNode.insertBefore(div, block.nextSibling);
            }
          }
        }
      } catch (e2) {
        console.warn("[foliate-host] bilingualInject failed:", e2);
      }
    },
    // Feature #56 WI-11: remove every `vreader-bilingual` node from
    // loaded section DOMs. With `targetSectionIndex` omitted, walks
    // every section (the safe default on disable / book close).
    // Safe to run multiple times — an empty NodeList is a no-op.
    bilingualClear(targetSectionIndex) {
      try {
        const contents = view.renderer?.getContents?.();
        if (!Array.isArray(contents) || contents.length === 0) return;
        for (const entry of contents) {
          const doc = entry?.doc;
          if (!doc) continue;
          const sectionIndex = typeof entry.index === "number" ? entry.index : -1;
          if (targetSectionIndex != null && sectionIndex !== targetSectionIndex) {
            continue;
          }
          const nodes = doc.querySelectorAll(
            ".vreader-bilingual[data-vreader-decoration]"
          );
          for (let i2 = 0; i2 < nodes.length; i2++) {
            const n2 = nodes[i2];
            if (n2.parentNode) {
              n2.parentNode.removeChild(n2);
            }
          }
        }
      } catch (e2) {
        console.warn("[foliate-host] bilingualClear failed:", e2);
      }
    },
    // Feature #77: insert an inline LOADING shimmer decoration after each
    // of `opts.loadingBids`' blocks while that unit's translation is being
    // fetched. Skips any block that already carries a decoration (a landed
    // translation OR an existing shimmer) so it never downgrades a translated
    // row or stacks duplicates. The shimmer node is `<div class="vreader-
    // bilingual vreader-bilingual-loading" data-vreader-decoration>` with two
    // `<div class="vreader-shimmer-bar">` children; the inject path above
    // replaces it in place (dropping the loading class) when the translation
    // lands. Mirrors `EPUBBilingualJS.bilingualInjectLoadingJS`.
    bilingualInjectLoading(opts) {
      try {
        const loadingBids = Array.isArray(opts?.loadingBids) ? opts.loadingBids : [];
        if (loadingBids.length === 0) return;
        const DECO = opts?.decorationAttribute || "data-vreader-decoration";
        const BID = opts?.blockIDAttribute || "data-vreader-bid";
        const CLS = opts?.blockClassName || "vreader-bilingual";
        const LOADING_CLS = opts?.loadingClassName || "vreader-bilingual-loading";
        const BAR_CLS = opts?.shimmerBarClassName || "vreader-shimmer-bar";
        const STYLE = opts?.styleCssText || "user-select: none; -webkit-user-select: none;";
        const targetSectionIndex = opts?.targetSectionIndex;
        const TARGET_CJK = !!opts?.targetIsCJK;
        const isHeading = (el) => !!(el && /^h[1-6]$/.test((el.localName || "").toLowerCase()));
        const WIDTHS = ["92%", "54%"];
        const HEADING_WIDTHS = ["72px"];
        const contents = view.renderer?.getContents?.();
        if (!Array.isArray(contents) || contents.length === 0) return;
        const esc = typeof CSS !== "undefined" && CSS.escape ? CSS.escape : (s2) => String(s2).replace(/[^a-zA-Z0-9_-]/g, "\\$&");
        for (const entry of contents) {
          const doc = entry?.doc;
          if (!doc) continue;
          const sectionIndex = typeof entry.index === "number" ? entry.index : -1;
          if (targetSectionIndex != null && sectionIndex !== targetSectionIndex) {
            continue;
          }
          for (let b2 = 0; b2 < loadingBids.length; b2++) {
            const block = doc.querySelector(
              "[" + BID + '="' + esc(loadingBids[b2]) + '"]'
            );
            if (!block) continue;
            const next = block.nextElementSibling;
            if (next && next.hasAttribute && next.hasAttribute(DECO) && next.classList && next.classList.contains(CLS)) {
              continue;
            }
            const heading = isHeading(block);
            const div = doc.createElement("div");
            div.className = CLS + " " + LOADING_CLS + (heading ? " vreader-bilingual--heading" + (TARGET_CJK ? " vreader-bilingual--cjk" : "") : "");
            div.setAttribute(DECO, "");
            div.style.cssText = STYLE;
            const widths = heading ? HEADING_WIDTHS : WIDTHS;
            for (let w2 = 0; w2 < widths.length; w2++) {
              const bar = doc.createElement("div");
              bar.className = BAR_CLS;
              bar.style.width = widths[w2];
              div.appendChild(bar);
            }
            if (block.parentNode) {
              block.parentNode.insertBefore(div, block.nextSibling);
            }
          }
        }
      } catch (e2) {
        console.warn("[foliate-host] bilingualInjectLoading failed:", e2);
      }
    },
    // Feature #77: remove ONLY the loading-shimmer decoration nodes (a failed
    // / cancelled prefetch), leaving landed translations intact. With
    // `targetSectionIndex` omitted, walks every loaded section. Idempotent.
    bilingualClearLoading(targetSectionIndex) {
      try {
        const contents = view.renderer?.getContents?.();
        if (!Array.isArray(contents) || contents.length === 0) return;
        for (const entry of contents) {
          const doc = entry?.doc;
          if (!doc) continue;
          const sectionIndex = typeof entry.index === "number" ? entry.index : -1;
          if (targetSectionIndex != null && sectionIndex !== targetSectionIndex) {
            continue;
          }
          const nodes = doc.querySelectorAll(
            ".vreader-bilingual-loading[data-vreader-decoration]"
          );
          for (let i2 = 0; i2 < nodes.length; i2++) {
            const n2 = nodes[i2];
            if (n2.parentNode) {
              n2.parentNode.removeChild(n2);
            }
          }
        }
      } catch (e2) {
        console.warn("[foliate-host] bilingualClearLoading failed:", e2);
      }
    },
    // Cleanup
    close() {
      checkedSectionSource = null;
      view.close();
      bookReady = false;
      currentBook = null;
    },
    // Debug
    getState() {
      return {
        bookReady,
        lastLocation: view.lastLocation,
        sections: currentBook?.sections?.length ?? 0
      };
    }
  };
  function serializeTOC(toc) {
    if (!toc) return [];
    return toc.map((item) => ({
      label: item.label ?? "",
      href: item.href ?? "",
      subitems: item.subitems ? serializeTOC(item.subitems) : []
    }));
  }
  post("bridge-ready", {});
})();
