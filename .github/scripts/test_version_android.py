"""Pruebas de version_android.py (corre con: python -m pytest .github/scripts)."""

import pytest

from version_android import (
    build_de_release,
    build_logico,
    codigo_android,
    main,
    problema,
)


def test_codigo_supera_lo_publicado_con_split_per_abi():
    assert codigo_android(466) == 10466
    assert codigo_android(1) > 2999
    assert codigo_android(466) > 2000 + 466


def test_patch_resta_el_desfase_y_tolera_bases_viejas():
    assert build_de_release("1.0.0+10466") == 466
    assert build_de_release("1.0.0+465") == 465  # base vieja, sin desfase
    assert build_logico(codigo_android(512)) == 512


def test_version_rara_falla():
    with pytest.raises(ValueError):
        build_de_release("1.0.0")


def test_verificar_bloquea_versioncode_bajo_o_distinto():
    assert problema(10466, 466) is None
    assert "downgrade" in problema(465, 465)
    assert "downgrade" in problema(2465, 465)
    assert "no es 10466" in problema(10467, 466)
    assert main(["verificar", "465", "465"]) == 1
    assert main(["verificar", "10466", "466"]) == 0
