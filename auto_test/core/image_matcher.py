import os
import logging
import cv2
import numpy as np
from PIL import Image

logger = logging.getLogger(__name__)


class ImageMatcher:
    def __init__(self, config: dict):
        self.config = config
        self.threshold = config["screenshots"].get("match_threshold", 0.8)
        self.ref_dir = os.path.abspath(
            os.path.join(os.path.dirname(__file__), config["screenshots"]["reference_dir"])
        )

    def find_image(self, screenshot, template_path: str, threshold: float = None) -> dict | None:
        if threshold is None:
            threshold = self.threshold
        if not os.path.isabs(template_path):
            template_path = os.path.join(self.ref_dir, template_path)
        if not os.path.exists(template_path):
            logger.error("Template not found: %s", template_path)
            return None
        screen_cv = self._pil_to_cv2(screenshot)
        template_cv = cv2.imread(template_path, cv2.IMREAD_COLOR)
        if template_cv is None:
            logger.error("Failed to read template: %s", template_path)
            return None
        result = cv2.matchTemplate(screen_cv, template_cv, cv2.TM_CCOEFF_NORMED)
        _, max_val, _, max_loc = cv2.minMaxLoc(result)
        if max_val >= threshold:
            h, w = template_cv.shape[:2]
            cx = max_loc[0] + w // 2
            cy = max_loc[1] + h // 2
            logger.info("Image matched: %s (score=%.3f) at (%d, %d)", template_path, max_val, cx, cy)
            return {"x": cx, "y": cy, "score": max_val, "rect": (max_loc[0], max_loc[1], w, h)}
        logger.debug("Image not matched: %s (score=%.3f < %.3f)", template_path, max_val, threshold)
        return None

    def wait_for_image(self, controller, template_path: str, timeout: float = 30,
                       interval: float = 0.5, threshold: float = None) -> dict | None:
        import time
        start = time.time()
        while time.time() - start < timeout:
            screenshot = controller.screenshot()
            result = self.find_image(screenshot, template_path, threshold)
            if result:
                return result
            time.sleep(interval)
        logger.warning("Timeout waiting for image: %s (%.1fs)", template_path, timeout)
        return None

    def click_image(self, controller, template_path: str, timeout: float = 30,
                    threshold: float = None) -> bool:
        result = self.wait_for_image(controller, template_path, timeout, threshold=threshold)
        if result:
            controller.click(result["x"], result["y"])
            return True
        return False

    def find_all(self, screenshot, template_path: str, threshold: float = None) -> list:
        if threshold is None:
            threshold = self.threshold
        if not os.path.isabs(template_path):
            template_path = os.path.join(self.ref_dir, template_path)
        if not os.path.exists(template_path):
            return []
        screen_cv = self._pil_to_cv2(screenshot)
        template_cv = cv2.imread(template_path, cv2.IMREAD_COLOR)
        if template_cv is None:
            return []
        result = cv2.matchTemplate(screen_cv, template_cv, cv2.TM_CCOEFF_NORMED)
        locations = np.where(result >= threshold)
        h, w = template_cv.shape[:2]
        matches = []
        for pt in zip(*locations[::-1]):
            matches.append({"x": pt[0] + w // 2, "y": pt[1] + h // 2, "rect": (pt[0], pt[1], w, h)})
        return matches

    @staticmethod
    def _pil_to_cv2(pil_img) -> np.ndarray:
        arr = np.array(pil_img)
        if len(arr.shape) == 3 and arr.shape[2] == 3:
            return cv2.cvtColor(arr, cv2.COLOR_RGB2BGR)
        return cv2.cvtColor(arr, cv2.COLOR_RGBA2BGR) if len(arr.shape) == 3 else arr

    def save_screenshot(self, screenshot, path: str):
        os.makedirs(os.path.dirname(path), exist_ok=True)
        screenshot.save(path)
        logger.info("Screenshot saved: %s", path)

    def capture_reference(self, controller, name: str, region: tuple = None):
        if region:
            img = controller.screenshot()
        else:
            img = controller.screenshot()
        path = os.path.join(self.ref_dir, f"{name}.png")
        os.makedirs(os.path.dirname(path), exist_ok=True)
        img.save(path)
        logger.info("Reference captured: %s", path)
        return path
