// Installed in WebKit's isolated client content world. Only the main frame is eligible.
(() => {
  const selector = 'a[href],button,input,textarea,[role=button],h1,h2,h3,summary'
  const compact = s => (s || '').trim().replace(/\s+/g,' ')
  function describe(node) {
    if (!node.isConnected || node.matches(':disabled,[aria-disabled=true]') ||
        node.closest('[inert],[hidden],[aria-hidden=true]')) return
    const b = node.getBoundingClientRect()
    if (b.width < 5 || b.height < 5 || b.bottom <= 0 || b.top >= innerHeight ||
        b.left >= innerWidth || b.right <= 0) return
    const x = (Math.max(0,b.left) + Math.min(innerWidth,b.right)) / 2
    const y = (Math.max(0,b.top) + Math.min(innerHeight,b.bottom)) / 2
    if (!node.contains(document.elementFromPoint(x,y))) return
    for (let el = node; el; el = el.parentElement) {
      const s = getComputedStyle(el)
      if (s.visibility !== 'visible' || +s.opacity < 0.6) return
    }
    const editable = node.matches('textarea,input')
    if (editable && (node.readOnly || !['textarea','search','text'].includes(node.type) ||
        /password|secret|passcode|login|username|otp|card|payment|pin|cc-|one-time|비밀번호|인증|카드/i
          .test([node.autocomplete,node.name,node.id,node.placeholder,node.ariaLabel].join(' ')))) return
    if (node.matches('a') && !/^https:$/.test(node.protocol)) return
    const label = compact(editable ? node.placeholder || node.ariaLabel || node.labels?.[0]?.innerText
      : node.innerText || node.ariaLabel || node.title)
    if (!label || label.length > 120) return
    const signature = JSON.stringify([location.href, label, node.tagName, node.type, node.href,
      node.form?.action, node.name, node.id, node.getAttribute('aria-label'), node.getAttribute('onclick'),
      Math.round(b.x),Math.round(b.y),Math.round(b.width),Math.round(b.height)])
    return { label, editable, signature }
  }
  let refs = []
  function inspect() {
    refs = []
    const elements = []
    for (const node of document.querySelectorAll(selector)) {
      const item = describe(node)
      if (!item) continue
      refs.push({node, signature:item.signature})
      elements.push({id:refs.length,label:item.label,editable:item.editable})
      if (refs.length === 60) break
    }
    return JSON.stringify(elements)
  }
  function use(id, action, text) {
    const ref = refs[id - 1]
    if (!ref || describe(ref.node)?.signature !== ref.signature) return false
    const node = ref.node
    if (action === 'find') {
      node.animate([{outline:'3px solid #3458f6',outlineOffset:'2px',backgroundColor:'#b9f8ee'},
                    {outline:'3px solid #3458f6',outlineOffset:'3px'},
                    {outline:'3px solid transparent'}], {duration:4000})
      return true
    }
    refs = []
    if (action === 'tap' && !node.matches('h1,h2,h3,input,textarea,[type=submit]') &&
        !(node.matches('button') && node.form && node.type === 'submit')) {
      node.click()
      return true
    }
    if (action === 'type' && node.matches('textarea,input')) {
      node.value = text
      node.dispatchEvent(new Event('input', {bubbles:true}))
      return true
    }
    return false
  }
  function aim(id) {
    const ref = refs[id - 1]
    if (!ref || describe(ref.node)?.signature !== ref.signature) return null
    const b = ref.node.getBoundingClientRect()
    const v = window.visualViewport
    const x = (Math.max(v.offsetLeft, b.left) + Math.min(v.offsetLeft + v.width, b.right))/2
    const y = (Math.max(v.offsetTop, b.top) + Math.min(v.offsetTop + v.height, b.bottom))/2
    if (!ref.node.contains(document.elementFromPoint(x,y))) return null
    return [(x-v.offsetLeft)/v.width,(y-v.offsetTop)/v.height]
  }
  function hit(x,y) {
    const v = window.visualViewport
    const node = document.elementFromPoint(v.offsetLeft + x*v.width, v.offsetTop + y*v.height)
    if (!node) return 0
    const index = refs.findIndex(ref => ref.node.contains(node) && ref.signature === describe(ref.node)?.signature)
    return index + 1
  }
  globalThis.smartuse = { inspect, use, aim, hit }
})()
