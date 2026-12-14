package com.enterprise.pdf;

import com.lowagie.text.Document;
import com.lowagie.text.Paragraph;
import com.lowagie.text.pdf.PdfWriter;

import java.io.ByteArrayOutputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Map;

public class OpportunityPdfRenderer {
    public byte[] render(Map<String, Object> opportunity) throws Exception {
        Document document = new Document();
        ByteArrayOutputStream output = new ByteArrayOutputStream();

        try {
            PdfWriter.getInstance(document, output);
            document.open();
            document.add(new Paragraph("Closed Won Opportunity"));

            List<String> fieldNames = new ArrayList<>(opportunity.keySet());
            Collections.sort(fieldNames);
            for (String fieldName : fieldNames) {
                document.add(new Paragraph(fieldName + ": " + opportunity.get(fieldName)));
            }
        } finally {
            document.close();
        }

        return output.toByteArray();
    }
}
