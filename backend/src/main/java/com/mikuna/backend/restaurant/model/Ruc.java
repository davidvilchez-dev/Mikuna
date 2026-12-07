package com.mikuna.backend.restaurant.model;

import java.util.regex.Pattern;

/**
 * Formato del RUC peruano: 11 dígitos, con prefijo de tipo de contribuyente y dígito verificador (módulo 11).
 * No comprueba que exista ni a quién pertenece: eso lo verifica el administrador en SUNAT antes de aprobar.
 */
public final class Ruc {

    private static final Pattern SHAPE = Pattern.compile("^(10|15|16|17|20)[0-9]{9}$");
    private static final int[] WEIGHTS = {5, 4, 3, 2, 7, 6, 5, 4, 3, 2};

    private Ruc() {
    }

    public static boolean isValid(String ruc) {
        if (ruc == null || !SHAPE.matcher(ruc).matches()) {
            return false;
        }
        int sum = 0;
        for (int i = 0; i < WEIGHTS.length; i++) {
            sum += (ruc.charAt(i) - '0') * WEIGHTS[i];
        }
        return (11 - sum % 11) % 10 == ruc.charAt(10) - '0';
    }
}
