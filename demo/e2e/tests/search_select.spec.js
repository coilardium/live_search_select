// Smoke tests for the LiveSearchSelect hook, driven against the demo page.
const {test, expect} = require("@playwright/test")

const root = id => `#payment_${id}-lss`
const input = id => `${root(id)}-input`
const options = id => `${root(id)} .lss-option`
const status = id => `${root(id)}-status`

async function load(page) {
  await page.goto("/")
  await page.waitForSelector("[data-phx-main].phx-connected")
}

// Asserts the counter reached `n` and then stays there (no late extra events).
async function expectChangeCount(page, n) {
  await expect(page.locator("#change-count")).toHaveText(String(n))
  await page.waitForTimeout(600)
  await expect(page.locator("#change-count")).toHaveText(String(n))
}

async function formParams(page) {
  return JSON.parse(await page.locator("#form-params").textContent())
}

test.beforeEach(async ({page}) => {
  await load(page)
})

test("focus opens the list and loads the first page", async ({page}) => {
  await expect(page.locator(input("customer_id"))).toHaveAttribute("aria-expanded", "false")
  await page.focus(input("customer_id"))

  await expect(page.locator(root("customer_id"))).toHaveAttribute("data-open", "")
  await expect(page.locator(input("customer_id"))).toHaveAttribute("aria-expanded", "true")
  await expect(page.locator(options("customer_id"))).toHaveCount(20)
  await expect(page.locator(status("customer_id"))).toHaveText("20 results")
  // The saved value (customer 1) is marked selected in the list.
  await expect(page.locator(`${options("customer_id")}[data-value="1"]`)).toHaveAttribute("aria-selected", "true")
  await expect(page.locator(input("customer_id"))).toHaveValue("Chola Agnes")
})

test("typing filters without firing the form's phx-change", async ({page}) => {
  await page.click(input("payer_id"))
  await expect(page.locator(options("payer_id"))).toHaveCount(20)

  await page.locator(input("payer_id")).pressSequentially("chola", {delay: 40})
  await expect(page.locator(`${options("payer_id")}[data-label^="Chola"]`)).toHaveCount(20)
  await expect(page.locator(options("payer_id"))).toHaveCount(20)
  await expect(page.locator(status("payer_id"))).toHaveText("20 results")
  await expectChangeCount(page, 0)
})

test("fast typing shows only the last term's results", async ({page}) => {
  await page.click(input("customer_id"))
  // "m" is sent (and answered slowly, 400 ms), then "mw" overtakes it.
  await page.locator(input("customer_id")).fill("")
  await page.locator(input("customer_id")).pressSequentially("m", {delay: 0})
  await page.waitForTimeout(350)
  await page.locator(input("customer_id")).pressSequentially("w", {delay: 0})
  await page.waitForTimeout(1200)

  const labels = await page.locator(options("customer_id")).evaluateAll(els => els.map(e => e.dataset.label))
  expect(labels.length).toBeGreaterThan(0)
  for (const label of labels) expect(label.toLowerCase()).toContain("mw")
})

test("arrow keys move the active option and Enter picks it", async ({page}) => {
  const inp = page.locator(input("customer_id"))
  await inp.focus()
  await expect(page.locator(options("customer_id"))).toHaveCount(20)

  await inp.press("ArrowDown")
  await inp.press("ArrowDown")
  await inp.press("ArrowDown")
  await inp.press("ArrowUp")

  const active = page.locator(`${options("customer_id")}[data-active]`)
  await expect(active).toHaveCount(1)
  await expect(active).toHaveAttribute("data-value", "2")
  await expect(inp).toHaveAttribute("aria-activedescendant", await active.getAttribute("id"))

  await page.keyboard.press("End")
  await expect(active).toHaveAttribute("data-value", "20")
  await page.keyboard.press("Home")
  await expect(active).toHaveAttribute("data-value", "1")
  await inp.press("ArrowDown")

  await inp.press("Enter")
  await expect(page.locator(root("customer_id"))).not.toHaveAttribute("data-open", "")
  await expect(inp).toHaveAttribute("aria-expanded", "false")
  await expect(inp).toHaveValue("Mwila Agnes")
  await expectChangeCount(page, 1)
  await expect(page.locator("#last-target")).toHaveText("payment.customer_id")
  expect((await formParams(page)).customer_id).toBe("2")
  // Enter picked an option; it did not submit the form.
  await expect(page.locator("#submitted")).toHaveText("")
})

test("Escape, Tab and a click outside close the list", async ({page}) => {
  const inp = page.locator(input("customer_id"))
  const r = page.locator(root("customer_id"))

  await inp.focus()
  await expect(r).toHaveAttribute("data-open", "")
  await inp.press("Escape")
  await expect(r).not.toHaveAttribute("data-open", "")
  await expect(inp).toHaveAttribute("aria-expanded", "false")

  await inp.press("ArrowDown")
  await expect(r).toHaveAttribute("data-open", "")
  await inp.press("Tab")
  await expect(r).not.toHaveAttribute("data-open", "")

  await inp.click()
  await expect(r).toHaveAttribute("data-open", "")
  await page.click("h1")
  await expect(r).not.toHaveAttribute("data-open", "")
})

test("the toggle button opens and closes the list", async ({page}) => {
  const r = page.locator(root("country"))
  await page.click(`${root("country")} .lss-toggle`)
  await expect(r).toHaveAttribute("data-open", "")
  await expect(page.locator(input("country"))).toBeFocused()
  await page.click(`${root("country")} .lss-toggle`)
  await expect(r).not.toHaveAttribute("data-open", "")
})

test("scrolling to the bottom loads every page with no duplicates", async ({page}) => {
  await page.click(input("payer_id"))
  await expect(page.locator(options("payer_id"))).toHaveCount(20)
  const dropdown = page.locator(`${root("payer_id")} .lss-dropdown`)

  for (let i = 0; i < 60; i++) {
    if ((await page.locator(options("payer_id")).count()) >= 500) break
    await dropdown.evaluate(el => (el.scrollTop = el.scrollHeight))
    await page.waitForTimeout(150)
  }

  await expect(page.locator(options("payer_id"))).toHaveCount(500)
  await expect(page.locator(status("payer_id"))).toHaveText("500 results")
  await expect(page.locator(`${root("payer_id")} [data-lss-sentinel]`)).toHaveCount(0)
  const ids = await page.locator(options("payer_id")).evaluateAll(els => els.map(e => e.id))
  expect(new Set(ids).size).toBe(500)
  await expectChangeCount(page, 0)
})

test("ArrowDown past the last option loads the next page", async ({page}) => {
  const inp = page.locator(input("payee_id"))
  await inp.focus()
  await expect(page.locator(options("payee_id"))).toHaveCount(20)
  await page.keyboard.press("End")
  await inp.press("ArrowDown")
  await expect(page.locator(options("payee_id"))).toHaveCount(40)
})

test("single select by click shows the label and fires phx-change once", async ({page}) => {
  await page.click(input("payer_id"))
  await page.click(`${options("payer_id")}[data-value="3"]`)

  await expect(page.locator(input("payer_id"))).toHaveValue("Bwalya Agnes")
  await expect(page.locator(root("payer_id"))).not.toHaveAttribute("data-open", "")
  await expectChangeCount(page, 1)
  expect((await formParams(page)).payer_id).toBe("3")
  await expect(page.locator(`${root("payer_id")} input[type=hidden]`)).toHaveValue("3")
})

test("single select: typing without a pick restores the label on blur", async ({page}) => {
  const inp = page.locator(input("customer_id"))
  await inp.click()
  await inp.fill("zzz")
  await page.click("h1")
  await expect(inp).toHaveValue("Chola Agnes")
  await expectChangeCount(page, 0)
})

test("clear button empties a single select", async ({page}) => {
  await page.click(`${root("customer_id")} .lss-clear`)
  await expect(page.locator(input("customer_id"))).toHaveValue("")
  await expectChangeCount(page, 1)
  expect((await formParams(page)).customer_id).toBe("")
})

test("multiple: picks add chips, list stays open, Backspace removes the last chip", async ({page}) => {
  const inp = page.locator(input("tag_ids"))
  const chips = page.locator(`${root("tag_ids")} .lss-chip`)
  await expect(chips).toHaveCount(1)

  await inp.click()
  await page.click(`${options("tag_ids")}[data-value="urgent"]`)
  await expect(chips).toHaveCount(2)
  await expect(page.locator(root("tag_ids"))).toHaveAttribute("data-open", "")
  await expectChangeCount(page, 1)
  await expect(page.locator(`${options("tag_ids")}[data-value="urgent"]`)).toHaveAttribute("aria-selected", "true")

  await inp.pressSequentially("ref", {delay: 30})
  await expect(page.locator(options("tag_ids"))).toHaveCount(1)
  await inp.press("ArrowDown")
  await inp.press("Enter")
  await expect(chips).toHaveCount(3)
  await expect(inp).toHaveValue("")
  await expect(page.locator(root("tag_ids"))).toHaveAttribute("data-open", "")
  await expect(page.locator(options("tag_ids"))).toHaveCount(14)
  await expectChangeCount(page, 2)
  expect((await formParams(page)).tag_ids).toEqual(["vip", "urgent", "refund"])

  await inp.press("Backspace")
  await expect(chips).toHaveCount(2)
  await expectChangeCount(page, 3)
  expect((await formParams(page)).tag_ids).toEqual(["vip", "urgent"])
  await expect(page.locator(`${options("tag_ids")}[data-value="refund"]`)).toHaveAttribute("aria-selected", "false")

  // A chip's remove button.
  await page.click(`${root("tag_ids")} .lss-chip[data-value="vip"] .lss-chip-remove`)
  await expect(chips).toHaveCount(1)
  await expectChangeCount(page, 4)
})

test("static list filters and skips disabled options", async ({page}) => {
  const inp = page.locator(input("country"))
  await inp.click()
  await expect(page.locator(options("country"))).toHaveCount(9)
  await inp.pressSequentially("moz", {delay: 30})
  await expect(page.locator(options("country"))).toHaveCount(1)
  await expect(page.locator(`${options("country")}[data-disabled]`)).toHaveCount(1)
  await inp.press("ArrowDown")
  await inp.press("Enter")
  // Playwright won't click an aria-disabled element unless forced; a user still can.
  await page.click(`${options("country")}[data-value="MZ"]`, {force: true})
  await expectChangeCount(page, 0)
  await expect(inp).toHaveValue("moz")
  await expect(page.locator(root("country"))).toHaveAttribute("data-open", "")
  expect((await formParams(page)).country).toBe("")

  await inp.fill("")
  await inp.pressSequentially("zam", {delay: 30})
  // Wait for the "zam" results themselves: the old "moz" list stays up during the debounce.
  // "Mozambique" also contains "zam", so ArrowDown must skip it as disabled.
  await expect(page.locator(`${options("country")}[data-value="ZM"]`)).toHaveCount(1)
  await expect(page.locator(options("country"))).toHaveCount(2)
  await inp.press("ArrowDown")
  await inp.press("Enter")
  await expect(inp).toHaveValue("Zambia")
  await expectChangeCount(page, 1)
})

test("two selects on one form stay independent", async ({page}) => {
  await page.click(input("payer_id"))
  await page.click(`${options("payer_id")}[data-value="5"]`)
  await expectChangeCount(page, 1)

  await expect(page.locator(input("payee_id"))).toHaveValue("")
  await expect(page.locator(root("payee_id"))).not.toHaveAttribute("data-open", "")
  await expect(page.locator(options("payee_id"))).toHaveCount(0)
  const params = await formParams(page)
  expect(params.payer_id).toBe("5")
  expect(params.payee_id).toBe("")

  await page.click(input("payee_id"))
  await expect(page.locator(options("payee_id"))).toHaveCount(20)
  await expect(page.locator(options("payer_id"))).toHaveCount(20)
  await expect(page.locator(root("payer_id"))).not.toHaveAttribute("data-open", "")
})

test("dependent wallet select empties and reloads when the customer changes", async ({page}) => {
  const wallet = page.locator(input("wallet_id"))
  await wallet.click()
  await expect(page.locator(options("wallet_id"))).toHaveCount(3)
  await expect(page.locator(options("wallet_id")).first()).toHaveAttribute("data-label", /customer 1\)/)
  await page.click("h1")

  // Picking another customer empties the wallet (the demo page's rule) ...
  await page.click(input("customer_id"))
  await page.click(`${options("customer_id")}[data-value="2"]`)
  await expectChangeCount(page, 1)
  await expect(wallet).toHaveValue("")
  await expect(page.locator(`${root("wallet_id")} [data-missing]`)).toHaveCount(0)
  expect((await formParams(page)).wallet_id).toBe("")

  // ... and the wallet list now offers only that customer's wallets.
  await wallet.click()
  await expect(page.locator(options("wallet_id"))).toHaveCount(3)
  const labels = await page.locator(options("wallet_id")).evaluateAll(els => els.map(e => e.dataset.label))
  for (const label of labels) expect(label).toContain("customer 2)")
  await page.click(`${options("wallet_id")}[data-value="2-main"]`)
  await expectChangeCount(page, 2)
  expect((await formParams(page)).wallet_id).toBe("2-main")
})

test("clearing the customer empties the wallet and leaves the rest alone", async ({page}) => {
  const before = await formParams(page)
  await page.click(`${root("customer_id")} .lss-clear`)
  await expectChangeCount(page, 1)
  await expect(page.locator(input("wallet_id"))).toHaveValue("")
  await expect(page.locator(`${root("wallet_id")} .lss-clear`)).toHaveCount(0)
  const after = await formParams(page)
  expect(after.customer_id).toBe("")
  expect(after.wallet_id).toBe("")
  expect(after.tag_ids).toEqual(before.tag_ids)
  await expect(page.locator(`${root("tag_ids")} .lss-chip[data-value="vip"]`)).toHaveCount(1)
})

test("a failing search shows an error and recovers on the next term", async ({page}) => {
  const inp = page.locator(input("payee_id"))
  await inp.click()
  await inp.fill("!fail")
  await expect(page.locator(status("payee_id"))).toHaveText("Search failed")
  await inp.fill("chola")
  await expect(page.locator(status("payee_id"))).toHaveText("20 results")
})

test("custom classes style the select and only that select", async ({page}) => {
  const r = page.locator(root("label_ids"))
  const inp = page.locator(input("label_ids"))
  const chips = page.locator(`${root("label_ids")} .lss-chip`)

  // class="brand" reaches the root, so the developer's control rule applies.
  await expect(r).toHaveClass(/\bbrand\b/)
  await expect(r.locator(".lss-control")).toHaveCSS("border-top-color", "rgb(0, 128, 0)")
  // A Tailwind utility (control_class="rounded-none") beats the theme's own radius.
  await expect(r.locator(".lss-control")).toHaveCSS("border-top-left-radius", "0px")
  await expect(page.locator(`${root("tag_ids")} .lss-control`)).not.toHaveCSS("border-top-left-radius", "0px")

  // option_class: the active option gets the custom background.
  await inp.click()
  await expect(page.locator(options("label_ids")).first()).toHaveClass(/\bbrand-option\b/)
  await inp.press("ArrowDown")
  const active = page.locator(`${options("label_ids")}[data-active]`)
  await expect(active).toHaveCount(1)
  await expect(active).toHaveCSS("background-color", "rgb(0, 0, 255)")
  const picked = await active.getAttribute("data-value")

  // chip_class on the new chip; the picked option shows the custom selected colour.
  await inp.press("Enter")
  await expect(chips).toHaveCount(1)
  await expect(chips.first()).toHaveClass(/\bbrand-chip\b/)
  await expect(chips.first()).toHaveCSS("background-color", "rgb(255, 200, 0)")
  await expect(page.locator(`${options("label_ids")}[data-value="${picked}"]`)).toHaveCSS("color", "rgb(255, 0, 0)")
  expect((await formParams(page)).label_ids).toEqual([picked])

  // The other tag select on the page keeps the default look.
  const tagChip = page.locator(`${root("tag_ids")} .lss-chip`).first()
  await expect(tagChip).not.toHaveClass(/\bbrand-chip\b/)
  await expect(tagChip).not.toHaveCSS("background-color", "rgb(255, 200, 0)")
  await expect(page.locator(`${root("tag_ids")} .lss-control`)).not.toHaveCSS("border-top-color", "rgb(0, 128, 0)")
})

test("each × clears only the select it belongs to", async ({page}) => {
  // Single selects: fill payer and payee, then clear payer only.
  await page.click(input("payer_id"))
  await page.click(`${options("payer_id")}[data-value="5"]`)
  await expectChangeCount(page, 1)
  await page.click(input("payee_id"))
  await page.click(`${options("payee_id")}[data-value="7"]`)
  await expectChangeCount(page, 2)
  const payeeLabel = await page.locator(input("payee_id")).inputValue()
  expect(payeeLabel).not.toBe("")

  await page.click(`${root("payer_id")} .lss-clear`)
  await expectChangeCount(page, 3)
  await expect(page.locator(input("payer_id"))).toHaveValue("")
  await expect(page.locator(`${root("payer_id")} .lss-clear`)).toHaveCount(0)
  await expect(page.locator(input("payee_id"))).toHaveValue(payeeLabel)
  await expect(page.locator(`${root("payee_id")} .lss-clear`)).toHaveCount(1)
  let params = await formParams(page)
  expect(params.payer_id).toBe("")
  expect(params.payee_id).toBe("7")
  expect(params.customer_id).toBe("1")

  // Multiple selects: a chip's × in Labels leaves Tags alone.
  await page.click(input("label_ids"))
  await page.click(`${options("label_ids")}[data-value="vip"]`)
  await expectChangeCount(page, 4)
  await page.click(`${root("label_ids")} .lss-chip[data-value="vip"] .lss-chip-remove`)
  await expectChangeCount(page, 5)
  await expect(page.locator(`${root("label_ids")} .lss-chip`)).toHaveCount(0)
  await expect(page.locator(`${root("tag_ids")} .lss-chip[data-value="vip"]`)).toHaveCount(1)
  params = await formParams(page)
  // An empty multiple select sends one blank value so the field is still submitted (cast gives []).
  expect(params.label_ids).toBe("")
  expect(params.tag_ids).toEqual(["vip"])
})

test("with no CSS at all the list stays hidden until opened and still works", async ({page}) => {
  await page.evaluate(() => { for (const s of document.styleSheets) s.disabled = true })
  const dropdown = page.locator(`${root("country")} .lss-dropdown`)
  const inp = page.locator(input("country"))

  await expect(dropdown).toBeHidden()
  await inp.click()
  await expect(dropdown).toBeVisible()
  await expect(page.locator(options("country"))).toHaveCount(9)
  await page.click(`${options("country")}[data-value="ZM"]`)
  await expect(inp).toHaveValue("Zambia")
  await expect(dropdown).toBeHidden()
  await expectChangeCount(page, 1)
  // The other selects' lists stayed hidden throughout.
  await expect(page.locator(".lss-dropdown:visible")).toHaveCount(0)
})
