import base64
import io
import os
import tempfile
from unittest.mock import patch

from PIL import Image, ImageDraw, ImageFont
import pytest
import pt_autopilot as pt


def fixture():
    image = Image.new('RGB', (680, 100), '#202020')
    font = ImageFont.truetype(os.path.join(os.environ.get('WINDIR', 'C:/Windows'), 'Fonts', 'consola.ttf'), 16)
    ImageDraw.Draw(image).text((16, 20), 'Router1  192.168.13.1', font=font, fill='white')
    data = io.BytesIO()
    image.save(data, 'PNG')
    return base64.b64encode(data.getvalue()).decode('ascii')


@pytest.mark.skipif(not pt.TESSERACT_CMD or os.name != 'nt', reason='Windows OCR fixture')
def test_real_dark_cli():
    with tempfile.TemporaryDirectory() as directory, patch.object(pt, 'SHOTS', directory):
        text, error = pt.ocr_image_data(fixture())
    assert not error
    assert 'Router1' in text and '192.168.13.1' in text, text


@pytest.mark.skipif(os.name != 'nt', reason='Windows font fixture')
def test_sparse_retry_for_blank_first_pass():
    with patch.object(pt, 'TESSERACT_CMD', 'fake'), patch.object(pt, '_tesseract_run', side_effect=['', 'SW1']) as reader:
        result = pt.ocr_image_data(fixture())
    assert result == ('SW1', '')
    assert [call.args[1] for call in reader.call_args_list] == [6, 11]
