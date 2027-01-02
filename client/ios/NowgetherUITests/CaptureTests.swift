import XCTest

final class CaptureTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        if app.state != .notRunning {
            app.terminate()
        }
    }

    private func openCameraIfNeeded(_ app: XCUIApplication) {
        let openButton = app.buttons["카메라 열기"]
        if openButton.waitForExistence(timeout: 2) {
            openButton.tap()
            return
        }
        XCTAssertTrue(app.buttons["촬영"].waitForExistence(timeout: 5),
                      "The app should either offer camera entry or already show the capture screen")
    }
    private func openDetails(_ app: XCUIApplication) {
        let details = app.buttons["capture-details"]
        XCTAssertTrue(details.waitForExistence(timeout: 8))
        details.tap()
        XCTAssertTrue(app.buttons["exposure-wb"].waitForExistence(timeout: 3))
    }

    func testCompactCameraAndDetails() {
        let app = XCUIApplication()
        app.launch()
        openCameraIfNeeded(app)
        let mode = app.staticTexts["capture-mode"]
        XCTAssertTrue(mode.waitForExistence(timeout: 8))
        XCTAssertEqual(mode.label, "AUTO")
        XCTAssertFalse(app.buttons["exposure-wb"].exists)
        openDetails(app)
        app.staticTexts["mode-A"].tap()
        app.buttons["exposure-aperture"].tap()
        app.buttons["capture-details"].tap()
        XCTAssertFalse(app.buttons["exposure-aperture"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["exposure-scale-aperture"].exists)
        XCTAssertEqual(mode.label, "A")
        XCTAssertTrue(app.buttons["촬영"].isEnabled)
        app.buttons["전체 자동"].tap()
        XCTAssertEqual(mode.label, "AUTO")
    }


    #if targetEnvironment(simulator)
    private func tapStillLife(_ app: XCUIApplication) {
        app.otherElements["focus-preview"].coordinate(withNormalizedOffset: CGVector(dx: 0.31, dy: 0.43)).tap()
    }

    func testPeopleRequireManualShutter() {
        let app = XCUIApplication()
        app.launchArguments = ["-guideFixture", "-personFixture"]
        app.launch()
        openCameraIfNeeded(app)
        let toggle = app.buttons["coach-toggle"]
        if toggle.value as? String == "꺼짐" { toggle.tap() }
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        let before = album.label
        tapStillLife(app)
        XCTAssertFalse(app.staticTexts["steady-status"].waitForExistence(timeout: 4))
        XCTAssertEqual(album.label, before)
        XCTAssertTrue(app.buttons["촬영"].isEnabled)
    }

    func testSteadyShutter() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-guideFixture"]
        app.launch()
        openCameraIfNeeded(app)
        let timer = app.buttons["steady-shutter"]
        let status = app.staticTexts["steady-status"]
        let toggle = app.buttons["coach-toggle"]
        if toggle.value as? String == "꺼짐" { toggle.tap() }
        XCTAssertEqual(timer.value as? String, "켜짐")
        XCTAssertFalse(status.exists)
        tapStillLife(app)
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(status.frame.midX,app.frame.width*0.8)
        XCTAssertLessThan(status.frame.midY,app.frame.height*0.2)
        XCTAssertTrue(["3","2","1"].contains(status.label))
        timer.tap()
        XCTAssertFalse(status.exists)
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        let count = try XCTUnwrap(Int(album.label.split(separator: " ").last.map(String.init) ?? ""))
        timer.tap()
        tapStillLife(app)
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "AutomaticCompositionTimer"
        shot.lifetime = .keepAlways
        add(shot)
        let saved = app.buttons["보관함 \(count+1)"]
        XCTAssertTrue(saved.waitForExistence(timeout: 8))
        XCTAssertFalse(status.exists)
        sleep(4)
        XCTAssertTrue(saved.exists)
        let stage = app.staticTexts["coach-stage"]
        stage.swipeLeft()
        XCTAssertFalse(status.exists)
        stage.swipeRight()
        XCTAssertFalse(status.exists)
        tapStillLife(app)
        XCTAssertTrue(status.waitForExistence(timeout: 3))
        timer.tap()
        XCTAssertFalse(status.exists)
        timer.tap()
        app.otherElements["focus-preview"].coordinate(withNormalizedOffset: CGVector(dx: 0.31, dy: 0.43)).tap()
        XCTAssertTrue(status.waitForExistence(timeout: 3))
        app.buttons["촬영"].tap()
        XCTAssertTrue(app.buttons["보관함 \(count+2)"].waitForExistence(timeout: 8))
        XCTAssertFalse(status.exists)
    }

    func testCountdownLeavesComposition() {
        let app = XCUIApplication()
        app.launchArguments = ["-guideFixture"]
        app.launch()
        openCameraIfNeeded(app)
        let toggle = app.buttons["coach-toggle"]
        if toggle.value as? String == "꺼짐" { toggle.tap() }
        let status = app.staticTexts["steady-status"]
        XCTAssertFalse(status.exists)
        tapStillLife(app)
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        app.buttons["coach-next"].tap()
        XCTAssertTrue(status.waitForNonExistence(timeout: 1))
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        let before = album.label
        sleep(4)
        XCTAssertEqual(album.label,before)
    }

    func testCompositionIndicators() {
        let app = XCUIApplication()
        app.launchArguments = ["-guideFixture"]
        app.launch()
        openCameraIfNeeded(app)
        let toggle = app.buttons["coach-toggle"]
        if toggle.value as? String == "꺼짐" { toggle.tap() }
        let guide = app.staticTexts["composition-status"]
        XCTAssertTrue(guide.waitForExistence(timeout: 6))
        XCTAssertTrue(guide.label.contains("위치 일치"))
        XCTAssertTrue(guide.label.contains("8°"))
        XCTAssertTrue(guide.label.contains("2.0×"))
        XCTAssertFalse(app.descendants(matching: .any)["coach-target"].exists)
        toggle.tap()
        XCTAssertFalse(guide.exists)
    }

    func testRetapReframesSubject() throws {
        let app = XCUIApplication()
        app.launch()
        openCameraIfNeeded(app)
        let toggle = app.buttons["coach-toggle"]
        if toggle.value as? String == "꺼짐" { toggle.tap() }
        let preview = app.otherElements["focus-preview"]
        let stage = app.staticTexts["coach-stage"]
        let anchor = app.descendants(matching: .any)["coach-subject-anchor"]
        XCTAssertTrue(anchor.waitForExistence(timeout: 6))
        let frame = preview.frame
        let marker = app.descendants(matching: .any)["focus-marker"]
        preview.coordinate(withNormalizedOffset: CGVector(dx: 0.75,dy: 0.22)).tap()
        XCTAssertTrue(marker.waitForExistence(timeout: 2))
        XCTAssertTrue(marker.waitForNonExistence(timeout: 4))
        XCTAssertGreaterThan(anchor.frame.midX,frame.midX)
        app.buttons["coach-next"].tap()
        XCTAssertTrue(stage.label.contains("밝기"))
        let cake = preview.coordinate(withNormalizedOffset: CGVector(dx: 0.31,dy: 0.43))
        cake.tap()
        XCTAssertTrue(marker.waitForExistence(timeout: 2))
        XCTAssertEqual(marker.frame.midX,cake.screenPoint.x,accuracy: 4)
        XCTAssertTrue(marker.waitForNonExistence(timeout: 4))
        XCTAssertTrue(stage.label.hasPrefix("구도 ·"), stage.label)
        XCTAssertEqual(anchor.frame.midX,frame.minX+frame.width*0.31,accuracy: 32)
        let title = stage.label
        cake.tap()
        XCTAssertTrue(marker.waitForExistence(timeout: 2))
        XCTAssertTrue(marker.waitForNonExistence(timeout: 4))
        XCTAssertEqual(stage.label,title)
    }

    func testAutomaticComposition() throws {
        let app = XCUIApplication()
        app.launch()
        openCameraIfNeeded(app)
        let toggle = app.buttons["coach-toggle"]
        if toggle.value as? String == "꺼짐" { toggle.tap() }
        let anchor = app.descendants(matching: .any)["coach-subject-anchor"]
        XCTAssertTrue(anchor.waitForExistence(timeout: 6))
        let stage = app.staticTexts["coach-stage"]
        let original = stage.label
        print("AUTOFRAMING", original)
        let frame = app.otherElements["focus-preview"].frame
        // The café fixture contains a cake on the left, not the long dark window rail.
        XCTAssertEqual((anchor.frame.midX - frame.minX) / frame.width, 0.31, accuracy: 0.12)
        XCTAssertEqual((anchor.frame.midY - frame.minY) / frame.height, 0.42, accuracy: 0.08)
        XCTAssertTrue(original.contains("↔"))
        XCTAssertTrue(original.hasPrefix("구도 ·"))
        XCTAssertTrue(app.otherElements["focus-preview"].frame.contains(CGPoint(x: anchor.frame.midX, y: anchor.frame.midY)))
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "AutomaticComposition"
        shot.lifetime = .keepAlways
        add(shot)
        if original.contains("↔") {
            stage.swipeLeft()
            XCTAssertNotEqual(stage.label, original)
            stage.swipeRight()
            XCTAssertEqual(stage.label, original)
            let preview = app.otherElements["focus-preview"]
            preview.swipeDown()
            let chosen = stage.label
            XCTAssertNotEqual(chosen, original)
            sleep(1)
            XCTAssertEqual(stage.label, chosen)
            preview.swipeUp()
            XCTAssertEqual(stage.label, original)
            preview.swipeLeft()
            XCTAssertEqual(stage.label, chosen)
            preview.swipeRight()
            XCTAssertEqual(stage.label, original)
        }
        toggle.tap()
        XCTAssertFalse(anchor.exists)
        toggle.tap()
        XCTAssertTrue(anchor.waitForExistence(timeout: 6))
    }

    func testGuidedCompositionAndSettingNavigation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        openCameraIfNeeded(app)
        let toggle = app.buttons["coach-toggle"]
        if toggle.value as? String == "꺼짐" { toggle.tap() }
        let next = app.buttons["coach-next"]
        let stage = app.staticTexts["coach-stage"]
        let target = app.descendants(matching: .any)["coach-target"]
        let subjectAnchor = app.descendants(matching: .any)["coach-subject-anchor"]
        XCTAssertTrue(subjectAnchor.waitForExistence(timeout: 5))
        app.otherElements["focus-preview"].tap()
        XCTAssertTrue(subjectAnchor.waitForExistence(timeout: 2), "The selected subject location remains visible")
        XCTAssertTrue(app.staticTexts["coach-hint"].waitForExistence(timeout: 2))
        let currentHint = app.staticTexts["coach-hint"].label
        let focusMarker = app.descendants(matching: .any)["focus-marker"]
        XCTAssertTrue(target.waitForExistence(timeout: 2), "hint=\(currentHint), focus marker=\(focusMarker.exists)")
        XCTAssertTrue(focusMarker.waitForNonExistence(timeout: 3))
        XCTAssertTrue(target.exists, "The composition guide remains anchored after the focus marker fades")
        let preview = app.otherElements["focus-preview"]
        let previewFrame = preview.frame
        let oldAnchor = subjectAnchor.frame
        preview.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.28)).tap()
        XCTAssertTrue(subjectAnchor.exists, "Retapping can relocate the composition anchor")
        let newAnchor = subjectAnchor.frame
        XCTAssertGreaterThan(hypot(newAnchor.midX - oldAnchor.midX, newAnchor.midY - oldAnchor.midY), 40,
                             "Retapping must move the visible anchor to the new focus location")
        XCTAssertEqual(newAnchor.midX, previewFrame.minX + previewFrame.width * 0.72, accuracy: 24)
        XCTAssertEqual(newAnchor.midY, previewFrame.minY + previewFrame.height * 0.28, accuracy: 24)
        toggle.tap()
        XCTAssertFalse(target.exists)
        XCTAssertFalse(next.exists)
        toggle.tap()
        for title in ["밝기", "조리개", "셔터", "촬영 준비", "구도"] {
            let visibleStep = XCTAttachment(screenshot: app.screenshot())
            visibleStep.name = "Before " + title
            add(visibleStep)
            XCTAssertTrue(next.isHittable)
            next.tap()
            XCTAssertTrue(stage.label.contains(title), "Expected \(title), saw \(stage.label)")
            XCTAssertTrue(app.buttons["촬영"].isEnabled)
            XCTAssertFalse(app.buttons["exposure-iso"].exists)
            if title != "구도" { XCTAssertFalse(target.exists) }
        }
        XCTAssertTrue(subjectAnchor.waitForExistence(timeout: 5))
    }

    func testCoachingKeepsLockedExposureAndWorksWithoutAnalysis() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        for unavailable in [false, true] {
            app.launchArguments = unavailable ? ["-noCoachAnalysis"] : []
            app.launch()
            openCameraIfNeeded(app)
            openDetails(app)
            let toggle = app.buttons["coach-toggle"]
            if toggle.value as? String == "꺼짐" { toggle.tap() }
            let locked = app.buttons["exposure-shutter"]
            locked.tap()
            app.buttons["1/60"].tap()
            locked.tap()
            let preview = app.otherElements["focus-preview"]
            let hint = app.staticTexts["coach-hint"]
            preview.tap()
            if !unavailable {
                XCTAssertTrue(hint.waitForExistence(timeout: 3))
                preview.coordinate(withNormalizedOffset: CGVector(dx: 0.33, dy: 0.33)).tap()
                XCTAssertFalse(hint.exists)
                toggle.tap()
                preview.tap()
            }
            XCTAssertFalse(hint.exists)
            XCTAssertTrue(locked.label.contains("1/60"))
            let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
            let count = try XCTUnwrap(Int(album.label.split(separator: " ").last.map(String.init) ?? ""))
            app.buttons["촬영"].tap()
            XCTAssertTrue(app.buttons["보관함 \(count + 1)"].waitForExistence(timeout: 8))
            XCTAssertTrue(locked.label.contains("1/60"))
            if !unavailable { toggle.tap() }
            app.terminate()
        }
    }
    #endif

    #if targetEnvironment(simulator)
    func testExportPhoto() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        openCameraIfNeeded(app)
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        let count = try XCTUnwrap(Int(album.label.split(separator: " ").last.map(String.init) ?? ""))
        app.buttons["촬영"].tap()
        let saved = app.buttons["보관함 \(count + 1)"]
        XCTAssertTrue(saved.waitForExistence(timeout: 8))
        saved.tap()
        let export = app.buttons["export-photo"].firstMatch
        XCTAssertTrue(export.waitForExistence(timeout: 5))
        if !export.isHittable { app.swipeUp() }
        export.tap()
        let systemAlert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if systemAlert.waitForExistence(timeout: 3) {
            let allow = systemAlert.buttons.matching(NSPredicate(format: "label IN %@", ["Allow", "허용", "OK", "확인"])).firstMatch
            XCTAssertTrue(allow.exists)
            allow.tap()
        }
        XCTAssertTrue(app.alerts["사진 앱에 저장했어요."].waitForExistence(timeout: 8))
        app.buttons["확인"].tap()
        app.buttons["닫기"].tap()
        XCTAssertTrue(saved.waitForExistence(timeout: 4))
    }

    func testResultFirst() {
        let app = XCUIApplication()
        app.launch()
        openCameraIfNeeded(app)
        let result = app.buttons["saved-result"]
        XCTAssertFalse(result.exists)
        app.buttons["촬영"].tap()
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        result.tap()
        let tip = app.buttons["촬영 정보와 팁"].firstMatch
        XCTAssertTrue(tip.waitForExistence(timeout: 6))
        XCTAssertFalse(app.staticTexts["추가 색감 효과 없이 촬영했어요."].exists)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.34))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(tip.isHittable)
        tip.tap()
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        XCTAssertTrue(app.staticTexts["추가 색감 효과 없이 촬영했어요."].firstMatch.waitForExistence(timeout: 4))
        app.buttons["닫기"].tap()
        XCTAssertTrue(app.buttons["촬영"].waitForExistence(timeout: 6))
        XCTAssertFalse(result.exists)
    }

    func testAlbumComparison() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        XCTAssertTrue(album.waitForExistence(timeout: 10))
        let initial = try XCTUnwrap(Int(album.label.split(separator: " ").last.map(String.init) ?? ""))
        if initial == 0 {
            album.tap()
            XCTAssertTrue(app.staticTexts["사진을 찍으면 여기에 저장돼요."].waitForExistence(timeout: 5))
            app.buttons["닫기"].tap()
        }
        openCameraIfNeeded(app)
        app.buttons["촬영"].tap()
        XCTAssertTrue(app.buttons["보관함 \(initial + 1)"].waitForExistence(timeout: 5))
        if initial == 0 {
            album.tap()
            XCTAssertTrue(app.staticTexts["한 장 더 찍으면 최근 두 장을 비교할 수 있어요."].waitForExistence(timeout: 5))
            app.buttons["닫기"].tap()
        }
        app.buttons["촬영"].tap()
        XCTAssertTrue(app.buttons["보관함 \(initial + 2)"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        app.buttons["보관함 \(initial + 2)"].tap()
        app.buttons["최근 두 장 비교"].tap()
        XCTAssertTrue(app.staticTexts["이전 사진"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.images.matching(identifier: "비교 사진").element(boundBy: 1).waitForExistence(timeout: 5))
        XCTAssertLessThan(app.staticTexts["이전 사진"].frame.midX, app.staticTexts["최근 사진"].frame.midX)
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'ISO '")).count, 2)
        app.buttons["최근 두 장 비교"].tap()
        app.buttons["삭제"].firstMatch.tap()
        app.alerts.buttons["삭제"].tap()
        XCTAssertTrue(app.navigationBars["보관함 · \(initial + 1)"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        app.buttons["보관함 \(initial + 1)"].tap()
        if initial == 0 {
            XCTAssertTrue(app.staticTexts["한 장 더 찍으면 최근 두 장을 비교할 수 있어요."].waitForExistence(timeout: 5))
        } else {
            XCTAssertTrue(app.buttons["최근 두 장 비교"].waitForExistence(timeout: 5))
        }
    }
    #endif

    func testCaptureAndReopen() throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        XCTAssertTrue(album.waitForExistence(timeout: 10))
        let initial = try XCTUnwrap(Int(album.label.split(separator: " ").last.map(String.init) ?? ""))
        openCameraIfNeeded(app)
        for index in 1...10 {
            app.buttons["촬영"].tap()
            XCTAssertTrue(app.buttons["보관함 \(initial + index)"].waitForExistence(timeout: 5))
        }
        app.terminate()
        app.launch()
        let saved = app.buttons["보관함 \(initial + 10)"]
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        saved.tap()
        XCTAssertTrue(app.buttons["삭제"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["삭제"].firstMatch.tap()
        app.alerts.buttons["삭제"].tap()
        XCTAssertTrue(app.navigationBars["보관함 · \(initial + 9)"].waitForExistence(timeout: 5))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons["보관함 \(initial + 9)"].waitForExistence(timeout: 10))
        #else
        throw XCTSkip("샘플 촬영은 시뮬레이터 전용")
        #endif
    }

    #if targetEnvironment(simulator)
    #if targetEnvironment(simulator)
    func testLensStopSelection() {
        let app = XCUIApplication()
        app.launchArguments = ["-simulateLensStops"]
        app.launch()
        openCameraIfNeeded(app)
        let wide = app.buttons["camera.zoom"]
        for id in ["camera.zoom.0.5×", "camera.zoom.2.5×", "camera.zoom"] {
            let stop = app.buttons[id]
            XCTAssertTrue(stop.isEnabled)
            stop.tap()
            XCTAssertFalse(stop.isEnabled)
        }
        XCTAssertFalse(wide.isEnabled)
    }
    #endif

    func testPinchZoomClampsAndResets() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        openCameraIfNeeded(app)
        let preview = app.otherElements["focus-preview"]
        let zoom = app.buttons["camera.zoom"]

        func waitForZoom(_ value: String) {
            let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: zoom)
            XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
        }

        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        waitForZoom("1×")
        preview.pinch(withScale: 0.5, velocity: -2)
        waitForZoom("1×")

        preview.pinch(withScale: 2, velocity: 2)
        XCTAssertTrue(zoom.isEnabled)
        let zoomBeforeFocus = zoom.value as? String
        XCTAssertNotEqual(zoomBeforeFocus, "1×")
        let marker = app.descendants(matching: .any)["focus-marker"]
        XCTAssertFalse(marker.exists)
        preview.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)).tap()
        XCTAssertTrue(marker.waitForExistence(timeout: 1))
        XCTAssertEqual(zoom.value as? String, zoomBeforeFocus)

        preview.pinch(withScale: 3, velocity: 2)
        preview.pinch(withScale: 3, velocity: 2)
        waitForZoom("5×")

        preview.pinch(withScale: 0.5, velocity: -2)
        XCTAssertNotEqual(zoom.value as? String, "5×")
        XCTAssertTrue(zoom.isEnabled)
        zoom.tap()
        waitForZoom("1×")
        XCTAssertFalse(zoom.isEnabled)
    }

    func testFailedSaveAllowsRetry() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        XCTAssertTrue(album.waitForExistence(timeout: 10))
        let initial = try XCTUnwrap(Int(album.label.split(separator: " ").last.map(String.init) ?? ""))
        openCameraIfNeeded(app)
        app.buttons["촬영"].tap()
        let original = app.buttons["보관함 \(initial + 1)"]
        XCTAssertTrue(original.waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = ["-failFirstSave"]
        app.launch()
        XCTAssertTrue(original.waitForExistence(timeout: 10))
        openCameraIfNeeded(app)
        app.buttons["촬영"].tap()
        XCTAssertTrue(app.alerts.buttons["확인"].waitForExistence(timeout: 5))
        app.alerts.buttons["확인"].tap()
        XCTAssertTrue(original.exists)

        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["시뮬레이터 · 샘플 촬영"].waitForExistence(timeout: 5))
        XCTAssertTrue(original.exists)
        XCTAssertTrue(app.buttons["촬영"].isEnabled)
        app.buttons["촬영"].tap()
        let recovered = app.buttons["보관함 \(initial + 2)"]
        XCTAssertTrue(recovered.waitForExistence(timeout: 5))

        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(recovered.waitForExistence(timeout: 10))
        recovered.tap()
        app.buttons["최근 두 장 비교"].tap()
        let photos = app.images.matching(identifier: "비교 사진")
        XCTAssertTrue(photos.element(boundBy: 1).waitForExistence(timeout: 5))
        XCTAssertEqual(photos.count, 2)
    }

    func testCameraAccessRecovery() {
        continueAfterFailure = false
        let app = XCUIApplication()
        for mode in ["denied", "restricted"] {
            app.launchEnvironment["NOW_CAMERA_ACCESS"] = mode
            app.launch()
            openCameraIfNeeded(app)
            XCTAssertTrue(app.buttons["닫기"].waitForExistence(timeout: 5))
            XCTAssertEqual(app.buttons["설정 열기"].exists, mode == "denied")
            XCTAssertFalse(app.buttons["촬영"].isEnabled)
            app.buttons["닫기"].tap()
            XCTAssertTrue(app.buttons["카메라 열기"].exists)
            app.terminate()
        }
    }

    func testCoachingShowsOneHintAndCanBeDisabled() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        openCameraIfNeeded(app)
        let toggle = app.buttons["coach-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        if toggle.value as? String == "꺼짐" { toggle.tap() }
        let preview = app.otherElements["focus-preview"]
        let hints = app.staticTexts.matching(identifier: "coach-hint")
        preview.tap()
        XCTAssertTrue(hints.firstMatch.waitForExistence(timeout: 2))
        XCTAssertEqual(hints.count, 1)
        toggle.tap()
        preview.tap()
        XCTAssertTrue(app.descendants(matching: .any)["focus-marker"].waitForExistence(timeout: 1))
        XCTAssertEqual(hints.count, 0)
        XCTAssertTrue(app.buttons["촬영"].isEnabled)
        toggle.tap()
        preview.coordinate(withNormalizedOffset: CGVector(dx: 0.33, dy: 0.33)).tap()
        XCTAssertEqual(hints.count, 0)
    }

    func testTapFocusAndAutomaticReturn() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        openCameraIfNeeded(app)
        let preview = app.otherElements["focus-preview"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        let point = preview.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4))
        point.tap()
        let marker = app.descendants(matching: .any)["focus-marker"]
        XCTAssertTrue(marker.waitForExistence(timeout: 1))
        XCTAssertEqual(marker.frame.midX, point.screenPoint.x, accuracy: 3)
        XCTAssertEqual(marker.frame.midY, point.screenPoint.y, accuracy: 3)
        XCTAssertTrue(marker.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["촬영"].isEnabled)
    }

    func testUnsupportedFocusLeavesShutterAvailable() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-unsupportedFocus"]
        app.launch()
        openCameraIfNeeded(app)
        app.otherElements["focus-preview"].tap()
        XCTAssertTrue(app.staticTexts["초점을 조절할 수 없어요."].waitForExistence(timeout: 2))
        XCTAssertFalse(app.descendants(matching: .any)["focus-marker"].exists)
        XCTAssertTrue(app.buttons["촬영"].isEnabled)
    }

    func testSessionInterruptionAndRetry() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-simulateCaptureEvents"]
        app.launch()
        openCameraIfNeeded(app)
        let shutter = app.buttons["촬영"]
        XCTAssertTrue(shutter.isEnabled)
        app.buttons["중단"].tap()
        XCTAssertTrue(app.staticTexts["카메라 사용이 잠시 중단됐어요."].waitForExistence(timeout: 5))
        XCTAssertFalse(shutter.isEnabled)
        app.buttons["복구"].tap()
        XCTAssertTrue(shutter.isEnabled)
        app.buttons["오류"].tap()
        XCTAssertTrue(app.buttons["카메라 다시 열기"].waitForExistence(timeout: 5))
        XCTAssertFalse(shutter.isEnabled)
        app.buttons["카메라 다시 열기"].tap()
        XCTAssertTrue(shutter.isEnabled)
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.staticTexts["시뮬레이터 · 샘플 촬영"].waitForExistence(timeout: 5))
        XCTAssertTrue(shutter.isEnabled)
    }
    #endif
}

extension CaptureTests {
    #if targetEnvironment(simulator)
    func testLandscapeBothDirectionsAndPortraitReturn() throws {
        let device = XCUIDevice.shared
        defer { device.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments = ["-authorizedCameraLaunch", "-simulateLensStops"]
        app.launch()
        let shutter = app.buttons["촬영"]
        let preview = app.otherElements["focus-preview"]
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        XCTAssertTrue(shutter.waitForExistence(timeout: 8))
        openDetails(app)
        let initial = try XCTUnwrap(Int(album.label.split(separator: " ").last.map(String.init) ?? ""))
        let fixed = [shutter, album, app.buttons["exposure-wb"], app.buttons["전체 자동"], app.buttons["exposure-aperture"],
                     app.buttons["exposure-shutter"], app.buttons["camera.zoom"]]
        app.staticTexts["mode-A"].tap()
        app.buttons["exposure-aperture"].tap()
        XCTAssertFalse(app.staticTexts["피사체를 탭해 초점 잡기  ·  두 손가락으로 확대"].exists)
        app.buttons["exposure-aperture"].tap()
        let original = fixed.map { $0.frame }
        let coaching = app.buttons["coach-toggle"]
        for (i, direction) in [UIDeviceOrientation.landscapeLeft, .landscapeRight].enumerated() {
            device.orientation = direction
            let positioned = NSPredicate { _, _ in
                let box = preview.frame
                return i == 0 ? coaching.frame.midX > box.maxX - 72 && coaching.frame.midY > box.midY
                              : coaching.frame.midX < box.minX + 72 && coaching.frame.midY < box.midY
            }
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: positioned, object: app)], timeout: 8), .completed)
            for (button, frame) in zip(fixed, original) {
                XCTAssertEqual(button.frame.midX, frame.midX, accuracy: 1)
                XCTAssertEqual(button.frame.midY, frame.midY, accuracy: 1)
            }
            XCTAssertTrue(shutter.isHittable)
            let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            screenshot.name = "Landscape \(i)"
            screenshot.lifetime = .keepAlways
            add(screenshot)
            for control in ["aperture", "wb", "shutter"] {
                XCTAssertTrue(app.buttons["exposure-" + control].isHittable)
            }

            XCTAssertEqual(app.staticTexts["exposureMode"].label, "A")
            app.buttons["exposure-aperture"].tap()
            XCTAssertTrue(app.buttons["ƒ4.0"].isHittable)
            XCTAssertFalse(app.buttons["camera.zoom"].exists)
            let scale = app.descendants(matching: .any)["exposure-scale-aperture"].frame
            XCTAssertTrue(i == 0 ? scale.maxX < coaching.frame.minX : scale.minX > coaching.frame.maxX)
            XCTAssertEqual(app.buttons[i == 0 ? "ƒ5.6" : "ƒ4.0"].frame.midX, scale.midX, accuracy: 2)
            let dial = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            dial.name = "Dial \(i)"
            dial.lifetime = .keepAlways
            add(dial)
            app.buttons["ƒ4.0"].tap()
            app.buttons["exposure-aperture"].tap()
            XCTAssertFalse(app.buttons["exposure-iso"].exists)
            let wb = app.buttons["exposure-wb"]
            wb.tap()
            app.buttons["6000K"].tap()
            XCTAssertTrue(wb.label.contains("6000K"))
            app.buttons["자동"].tap()
            XCTAssertTrue(wb.label.contains("AUTO"))
            wb.tap()
            app.buttons["camera.zoom.2.5×"].tap()
            app.buttons["camera.zoom"].tap()
            preview.coordinate(withNormalizedOffset: CGVector(dx: 0.38, dy: 0.52)).tap()
            XCTAssertTrue(app.descendants(matching: .any)["focus-marker"].waitForExistence(timeout: 2))
            shutter.tap()
            XCTAssertTrue(app.buttons["보관함 \(initial + i + 1)"].waitForExistence(timeout: 10))
        }
        device.orientation = .portrait
        let returned = NSPredicate { _, _ in
            shutter.isHittable && shutter.frame.midY > preview.frame.maxY
        }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: returned, object: app)], timeout: 5), .completed)
        XCTAssertTrue(shutter.isHittable)
        XCTAssertGreaterThan(shutter.frame.midY, preview.frame.maxY)
        XCTAssertTrue(app.buttons["exposure-aperture"].label.contains("ƒ4.0"))
    }

    func testFocusBrightnessFollowsRotation() throws {
        let device = XCUIDevice.shared
        defer { device.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments = ["-authorizedCameraLaunch"]
        app.launch()
        let preview = app.otherElements["focus-preview"]
        let sun = app.descendants(matching: .any)["focus-brightness"]
        XCTAssertTrue(preview.waitForExistence(timeout: 5))
        for direction in [UIDeviceOrientation.landscapeLeft, .landscapeRight] {
            device.orientation = .portrait
            preview.tap()
            XCTAssertTrue(sun.waitForExistence(timeout: 2))
            XCTAssertGreaterThan(sun.frame.height, sun.frame.width)
            device.orientation = direction
            let horizontal = NSPredicate { _, _ in sun.exists && sun.frame.width > sun.frame.height }
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: horizontal, object: app)], timeout: 3), .completed)
            let sign: CGFloat = direction == .landscapeLeft ? 1 : -1
            XCTAssertGreaterThan(sign * (sun.frame.midY - preview.frame.midY), 0)
            func drag(_ offset: CGFloat) {
                let start = sun.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                start.press(forDuration: 0.06, thenDragTo: start.withOffset(CGVector(dx: sign * offset, dy: 0)))
            }
            drag(36)
            XCTAssertGreaterThan(try XCTUnwrap(Double(sun.value as? String ?? "")), 0)
            drag(-60)
            XCTAssertLessThan(try XCTUnwrap(Double(sun.value as? String ?? "")), 0)
            sun.doubleTap()
            XCTAssertEqual(sun.value as? String, "+0.0")
        }
    }

    func testAuthorizedLaunchOpensCamera() {
        let app = XCUIApplication()
        app.launchArguments = ["-authorizedCameraLaunch"]
        app.launch()
        XCTAssertTrue(app.otherElements["focus-preview"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["카메라 열기"].exists)
        XCTAssertTrue(app.buttons["촬영"].isEnabled)
    }
    #endif

    func testExposureModes() {
        let app = XCUIApplication()
        app.launch()
        openCameraIfNeeded(app)
        openDetails(app)
        let mode = app.staticTexts["exposureMode"]
        let preview = app.otherElements["focus-preview"]
        XCTAssertFalse(app.buttons["exposure-iso"].exists)
        XCTAssertLessThan(app.buttons["exposure-aperture"].frame.midX, app.buttons["exposure-shutter"].frame.midX)
        app.staticTexts["mode-A"].tap()
        XCTAssertEqual(mode.label, "A")
        XCTAssertTrue(app.buttons["exposure-aperture"].label.contains("ƒ5.6"))
        XCTAssertTrue(app.buttons["exposure-shutter"].label.contains("AUTO"))
        app.staticTexts["mode-AUTO"].tap()
        XCTAssertTrue(app.buttons["exposure-aperture"].label.contains("AUTO"))
        let autoX = mode.frame.midX
        let shutterX = app.staticTexts["mode-S"].frame.midX
        XCTAssertLessThan(shutterX - autoX, 94)
        XCTAssertFalse(app.staticTexts["ISO 고정"].exists)
        mode.swipeLeft()
        XCTAssertEqual(mode.frame.midX, shutterX, accuracy: 1)
        XCTAssertEqual(app.staticTexts["mode-AUTO"].frame.midX, autoX, accuracy: 1)
        XCTAssertEqual(mode.label, "S")
        mode.swipeRight()
        XCTAssertEqual(mode.label, "AUTO")
        let initial = preview.frame
        let shutter = app.buttons["촬영"].frame
        app.buttons["exposure-shutter"].tap()
        XCTAssertEqual(preview.frame, initial)
        XCTAssertEqual(app.buttons["촬영"].frame, shutter)
        app.buttons["1/60"].tap()
        XCTAssertEqual(mode.label, "S")
        app.staticTexts["mode-M"].tap()
        XCTAssertEqual(mode.label, "M")
        app.buttons["exposure-shutter"].tap()
        app.buttons["자동"].tap()
        XCTAssertEqual(mode.label, "AUTO")
        app.buttons["전체 자동"].tap()
        XCTAssertEqual(mode.label, "AUTO")
    }
}

extension CaptureTests {
    func testExposureAcrossZoomAndInterruption() {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-simulateCaptureEvents"]
        app.launch()
        openCameraIfNeeded(app)
        openDetails(app)
        let mode = app.staticTexts["exposureMode"]
        XCTAssertEqual(mode.label, "AUTO")
        let shutter = app.buttons["exposure-shutter"]
        shutter.tap()
        app.buttons["1/60"].tap()
        shutter.tap()
        let preview = app.otherElements["focus-preview"]
        preview.pinch(withScale: 2, velocity: 2)
        let zoom = app.buttons["camera.zoom"]
        XCTAssertTrue(zoom.isEnabled)
        XCTAssertEqual(mode.label, "S")
        XCTAssertTrue(shutter.label.contains("1/60"))
        app.buttons["중단"].tap()
        XCTAssertTrue(app.staticTexts["카메라 사용이 잠시 중단됐어요."].waitForExistence(timeout: 5))
        app.buttons["복구"].tap()
        XCTAssertTrue(shutter.waitForExistence(timeout: 5))
        XCTAssertTrue(shutter.label.contains("1/60"))
        XCTAssertEqual(mode.label, "S")
        preview.pinch(withScale: 2, velocity: 2)
        let before = zoom.value as? String
        XCTAssertTrue(zoom.isEnabled)
        app.buttons["전체 자동"].tap()
        XCTAssertEqual(mode.label, "AUTO")
        XCTAssertEqual(zoom.value as? String, before)
        XCTAssertTrue(shutter.label.contains("AUTO"))
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        let previous = album.label
        app.buttons["촬영"].tap()
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", previous), object: album)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 8), .completed)
        #endif
    }
}

extension CaptureTests {
#if targetEnvironment(simulator)
    func testAutoDialsStartAtCurrentMeteredValues() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchEnvironment["NOW_AUTO_ISO"] = "320"
        app.launchEnvironment["NOW_AUTO_SECONDS"] = "0.008"
        app.launchEnvironment["NOW_AUTO_BIAS"] = "0.7"
        app.launch()
        openCameraIfNeeded(app)
        openDetails(app)

        let cases: [(String, String, String)] = [
            ("wb", "5500K", "AUTO 기준 5500K"),
            ("aperture", "ƒ16.0", "AUTO 기준 ƒ16.0"),
            ("shutter", "1/125", "AUTO 기준 1/125")
        ]
        for (control, centeredValue, expectedHint) in cases {
            app.buttons["exposure-\(control)"].tap()
            let dial = app.descendants(matching: .any)["exposure-scale-\(control)"]
            XCTAssertTrue(dial.waitForExistence(timeout: 3))
            XCTAssertEqual(dial.value as? String, "AUTO")
            XCTAssertTrue(dial.label.contains(expectedHint))
            let centered = app.buttons[centeredValue]
            XCTAssertTrue(centered.waitForExistence(timeout: 3))
            XCTAssertEqual(centered.frame.midX, dial.frame.midX, accuracy: 4)
            XCTAssertEqual(centered.frame.midY, dial.frame.midY, accuracy: 20)
            app.buttons["exposure-\(control)"].tap()
        }
    }
#endif
}

extension CaptureTests {
    func testVirtualApertureComparisonAndReset() throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        XCTAssertTrue(album.waitForExistence(timeout: 10))
        let count = try XCTUnwrap(Int(album.label.split(separator: " ").last.map(String.init) ?? ""))
        openCameraIfNeeded(app)
        openDetails(app)
        app.buttons["촬영"].tap()
        XCTAssertTrue(app.buttons["보관함 \(count + 1)"].waitForExistence(timeout: 10))
        let aperture = app.buttons["exposure-aperture"]
        XCTAssertTrue(aperture.label.contains("AUTO"))
        let preview = app.otherElements["focus-preview"]
        preview.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.4)).tap()
        aperture.tap()
        app.buttons["ƒ5.6"].tap()
        XCTAssertTrue(aperture.label.contains("ƒ5.6"))
        app.buttons["자동"].tap()
        XCTAssertTrue(aperture.label.contains("AUTO"))
        app.buttons["ƒ5.6"].tap()
        app.buttons["ƒ2.8"].tap()
        app.buttons["ƒ1.2"].tap()
        XCTAssertTrue(aperture.label.contains("ƒ1.2"))
        aperture.tap()
        app.buttons["촬영"].tap()
        let saved = app.buttons["보관함 \(count + 2)"]
        XCTAssertTrue(saved.waitForExistence(timeout: 12))
        app.buttons["전체 자동"].tap()
        XCTAssertTrue(aperture.label.contains("AUTO"))
        app.terminate()
        app.launch()
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        saved.tap()
        app.buttons["최근 두 장 비교"].tap()
        XCTAssertTrue(app.staticTexts["가상 ƒ1.2"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts.matching(identifier: "가상 ƒ1.2").count, 1)
        #endif
    }
}


extension CaptureTests {
    func testExposureScaleTapDragAndReset() {
        continueAfterFailure = false
        let app = XCUIApplication()
        #if targetEnvironment(simulator)
        app.launchEnvironment["NOW_AUTO_SECONDS"] = "0.033"
        app.launchEnvironment["NOW_AUTO_ISO"] = "497"
        #endif
        app.launch()
        openCameraIfNeeded(app)
        openDetails(app)

        let shutter = app.buttons["exposure-shutter"]
        shutter.tap()
        let arc = app.descendants(matching: .any)["exposure-scale-shutter"]
        XCTAssertTrue(arc.waitForExistence(timeout: 5))
        XCTAssertEqual(arc.value as? String, "AUTO")
        let arcCenter = arc.frame.midX
        let ticks = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "1/"))
        guard let option = ticks.allElementsBoundByIndex.filter({
            $0.isHittable && abs($0.frame.midX - arcCenter) > 30
        }).min(by: { abs($0.frame.midX - arcCenter) < abs($1.frame.midX - arcCenter) }) else {
            return XCTFail("Missing adjacent shutter speed")
        }
        let speed = option.label
        let right = option.frame.midX > arcCenter
        app.buttons[speed].tap()
        waitForPosition(of: app.buttons[speed], coordinate: \.midX, near: arcCenter)
        XCTAssertEqual(arc.value as? String, speed)

        // Drag back toward the original value, even at the end of the range.
        let startPoint = arc.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22))
        let endPoint = arc.coordinate(withNormalizedOffset: CGVector(dx: right ? 0.75 : 0.25, dy: 0.22))
        startPoint.press(forDuration: 0.05, thenDragTo: endPoint, withVelocity: .fast, thenHoldForDuration: 0)
        let released = arc.value as? String
        XCTAssertTrue(released?.hasPrefix("1/") == true)
        XCTAssertNotEqual(released, speed)
        shutter.tap()
        shutter.tap()
        XCTAssertEqual(arc.value as? String, released)

        XCTAssertFalse(app.buttons["exposure-iso"].exists)
        XCTAssertFalse(shutter.label.contains("AUTO"))

        app.buttons["exposure-aperture"].tap()
        let aperture = app.descendants(matching: .any)["exposure-scale-aperture"]
        XCTAssertTrue(aperture.waitForExistence(timeout: 5))
        let fStop = app.buttons["ƒ5.6"]
        XCTAssertLessThan(fStop.frame.midX, arcCenter - 30)
        fStop.tap()
        waitForPosition(of: fStop, coordinate: \.midX, near: arcCenter)
        XCTAssertEqual(aperture.value as? String, "ƒ5.6")
        let start = aperture.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.45))
        let end = aperture.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.45))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        let held = aperture.value as? String
        XCTAssertNotEqual(held, "ƒ5.6")
        app.buttons["exposure-aperture"].tap()
        app.buttons["exposure-aperture"].tap()
        XCTAssertEqual(aperture.value as? String, held)
        app.buttons["전체 자동"].tap()
        XCTAssertFalse(aperture.exists)
    }

    private func waitForPosition(of element: XCUIElement, coordinate: KeyPath<CGRect, CGFloat>, near location: CGFloat) {
        let matchesPosition = NSPredicate { _, _ in
            element.exists && abs(element.frame[keyPath: coordinate] - location) < 3
        }
        let expectation = XCTNSPredicateExpectation(predicate: matchesPosition, object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 4), .completed)
    }
}

#if targetEnvironment(simulator)
extension CaptureTests {
    func testPreviewPixelsReflectApertureAndBrightness() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-previewStall"]
        app.launch()
        openCameraIfNeeded(app)
        openDetails(app)
        let toggle = app.buttons["coach-toggle"]
        let restore = toggle.value as? String == "켜짐"
        if restore { toggle.tap() }
        defer { if restore && toggle.exists { toggle.tap() } }
        let preview = app.otherElements["focus-preview"]

        // Measure the same patch of the café, away from the focus point and controls.
        func patch() throws -> (detail: Double, brightness: Double) {
            let frame = try XCTUnwrap(preview.screenshot().image.cgImage)
            let w = CGFloat(frame.width), h = CGFloat(frame.height)
            let crop = try XCTUnwrap(frame.cropping(to: CGRect(x: w * 0.04, y: h * 0.17,
                                                                width: w * 0.19, height: h * 0.24)))
            let ctx = try XCTUnwrap(CGContext(data: nil, width: 128, height: 128, bitsPerComponent: 8,
                                               bytesPerRow: 128, space: CGColorSpaceCreateDeviceGray(),
                                               bitmapInfo: CGImageAlphaInfo.none.rawValue))
            ctx.draw(crop, in: CGRect(x: 0, y: 0, width: 128, height: 128))
            let pixels = try XCTUnwrap(ctx.data).assumingMemoryBound(to: UInt8.self)
            var detail = 0, sum = 0
            for i in 0..<(128 * 128) {
                sum += Int(pixels[i])
                if i % 128 > 0 { detail += abs(Int(pixels[i]) - Int(pixels[i - 1])) }
            }
            return (Double(detail), Double(sum))
        }

        let base = try patch()
        let aperture = app.buttons["exposure-aperture"]
        aperture.tap()
        app.buttons["ƒ5.6"].tap()
        aperture.tap()
        func waitForPatch(_ check: @escaping (Double, Double) -> Bool) {
            let changed = NSPredicate { _, _ in
                guard let current = try? patch() else { return false }
                return check(current.detail, current.brightness)
            }
            let sample = XCTNSPredicateExpectation(predicate: changed, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [sample], timeout: 6), .completed)
        }
        waitForPatch { detail, _ in detail < base.detail * 0.8 }
        let neutral = try patch()
        // Simulate loss of video delivery without resetting the selected aperture.
        waitForPatch { detail, _ in abs(detail - base.detail) < base.detail * 0.05 }
        XCTAssertTrue(aperture.label.contains("ƒ5.6"))
        aperture.tap()
        app.buttons["ƒ4.0"].tap()
        aperture.tap()
        waitForPatch { _, brightness in brightness > neutral.brightness * 1.03 }
        aperture.tap()
        app.buttons["ƒ8.0"].tap()
        aperture.tap()
        waitForPatch { _, brightness in brightness < neutral.brightness * 0.97 }
        app.buttons["전체 자동"].tap()
        waitForPatch { detail, _ in abs(detail - base.detail) < base.detail * 0.05 }
        XCTAssertFalse(app.buttons["exposure-bias"].exists)
        app.otherElements["focus-preview"].tap()
        let sun = app.descendants(matching: .any)["focus-brightness"]
        XCTAssertTrue(sun.waitForExistence(timeout: 3))
        sun.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            .press(forDuration: 0.08, thenDragTo: sun.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32)))
        waitForPatch { _, brightness in brightness > base.brightness * 1.01 }
    }
}
#endif

#if DEBUG && targetEnvironment(simulator)
extension CaptureTests {
    func testDebugSaveTimeIsSessionOnly() throws {
        let app = XCUIApplication()
        app.launch()
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        let count = try XCTUnwrap(Int(album.label.split(separator: " ").last.map(String.init) ?? ""))
        openCameraIfNeeded(app)
        app.buttons["촬영"].tap()
        let saved = app.buttons["보관함 \(count + 1)"]
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        saved.tap()
        let readout = app.staticTexts["debug-save-time"].firstMatch
        XCTAssertTrue(readout.waitForExistence(timeout: 5))
        XCTAssertTrue(readout.label.hasSuffix(" ms"))
        app.terminate()
        app.launch()
        saved.tap()
        XCTAssertTrue(app.navigationBars["보관함 · \(count + 1)"].waitForExistence(timeout: 5))
        XCTAssertFalse(readout.exists)
    }
}
#endif

#if targetEnvironment(simulator)
extension CaptureTests {
    func testLookPreviewAndSavedOriginal() throws {
        let app = XCUIApplication()
        app.launch()
        openCameraIfNeeded(app)
        let preview = app.otherElements["focus-preview"]
        XCTAssertTrue(app.buttons["자연"].waitForExistence(timeout: 5))
        func warmth() throws -> Int {
            let image = try XCTUnwrap(preview.screenshot().image.cgImage)
            let crop = try XCTUnwrap(image.cropping(to: CGRect(x: image.width/8, y: image.height/3,
                                                              width: image.width/4, height: image.height/4)))
            let ctx = try XCTUnwrap(CGContext(data:nil,width:16,height:16,bitsPerComponent:8,bytesPerRow:64,
                                               space:CGColorSpaceCreateDeviceRGB(),
                                               bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(crop, in: CGRect(x:0,y:0,width:16,height:16))
            let bytes = try XCTUnwrap(ctx.data).assumingMemoryBound(to:UInt8.self)
            return stride(from:0,to:1024,by:4).reduce(0) { $0 + Int(bytes[$1]) - Int(bytes[$1+2]) }
        }
        let base = try warmth()
        app.buttons["따뜻한"].tap()
        let changed = NSPredicate { _, _ in (try? warmth()).map { $0 > base + 256 } ?? false }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: changed, object: nil)], timeout: 6), .completed)
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        let count = try XCTUnwrap(Int(album.label.split(separator: " ").last.map(String.init) ?? ""))
        app.buttons["촬영"].tap()
        XCTAssertTrue(app.buttons["보관함 \(count + 1)"].waitForExistence(timeout: 12))
        app.buttons["필름"].tap()
        XCTAssertTrue(app.buttons["필름"].isSelected)
        app.buttons["촬영"].tap()
        XCTAssertTrue(app.buttons["보관함 \(count + 2)"].waitForExistence(timeout: 12))
        app.terminate()
        app.launch()
        openCameraIfNeeded(app)
        album.tap()
        XCTAssertTrue(app.staticTexts["필름 · 길게 눌러 원래 색감"].firstMatch.waitForExistence(timeout: 5))
    }

    func testWhiteBalance() throws {
        let app = XCUIApplication()
        app.launch()
        openCameraIfNeeded(app)
        openDetails(app)
        let wb = app.buttons["exposure-wb"]
        XCTAssertLessThan(app.buttons["exposure-aperture"].frame.midX, wb.frame.midX)
        XCTAssertLessThan(wb.frame.midX, app.buttons["exposure-shutter"].frame.midX)
        XCTAssertTrue(wb.label.contains("AUTO"))
        let preview = app.otherElements["focus-preview"]
        func warmth() throws -> Int {
            let image = try XCTUnwrap(preview.screenshot().image.cgImage)
            let crop = try XCTUnwrap(image.cropping(to: CGRect(x: image.width/8, y: image.height/3,
                                                              width: image.width/4, height: image.height/4)))
            let ctx = try XCTUnwrap(CGContext(data:nil,width:16,height:16,bitsPerComponent:8,bytesPerRow:64,
                                               space:CGColorSpaceCreateDeviceRGB(),
                                               bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(crop, in: CGRect(x:0,y:0,width:16,height:16))
            let bytes = try XCTUnwrap(ctx.data).assumingMemoryBound(to:UInt8.self)
            return stride(from:0,to:1024,by:4).reduce(0) { $0 + Int(bytes[$1]) - Int(bytes[$1+2]) }
        }
        let base = try warmth()
        func waitForColor(warmer: Bool) throws {
            let changed = NSPredicate { _, _ in
                guard let current = try? warmth() else { return false }
                return warmer ? current > base + 256 : current < base - 256
            }
            let result = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: changed, object: nil)], timeout: 6)
            let measured = try warmth()
            XCTAssertEqual(result, .completed, "WB baseline \(base), measured \(measured)")
        }
        wb.tap()
        app.buttons["5000K"].tap()
        wb.tap()
        XCTAssertTrue(wb.label.contains("5000K"))
        try waitForColor(warmer: false)
        wb.tap()
        app.buttons["5500K"].tap()
        app.buttons["6000K"].tap()
        wb.tap()
        try waitForColor(warmer: true)
        app.staticTexts["mode-A"].tap()
        XCTAssertTrue(wb.label.contains("6000K"))
        wb.tap()
        app.buttons["자동"].tap()
        XCTAssertTrue(wb.label.contains("AUTO"))
        XCTAssertEqual(app.staticTexts["exposureMode"].label, "A")
        app.buttons["6000K"].tap()
        wb.tap()
        let album = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '보관함 '")).firstMatch
        let before = album.label
        app.buttons["촬영"].tap()
        let saved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label != %@", before), object: album)
        XCTAssertEqual(XCTWaiter.wait(for: [saved], timeout: 8), .completed)
        app.buttons["전체 자동"].tap()
        XCTAssertTrue(wb.label.contains("AUTO"))
    }
}
#endif
