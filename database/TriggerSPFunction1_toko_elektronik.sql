DELIMITER $$

DROP FUNCTION IF EXISTS fn_ambil_harga$$
CREATE FUNCTION fn_ambil_harga(p_idbarang INT, p_jenis VARCHAR(10)) 
RETURNS INT
DETERMINISTIC
BEGIN
    DECLARE v_harga_dasar INT DEFAULT 0;
    DECLARE v_margin DECIMAL(5,2) DEFAULT 0;
    
    SELECT harga INTO v_harga_dasar FROM barang WHERE idbarang = p_idbarang;
    
    IF p_jenis = 'JUAL' THEN
        SELECT COALESCE(persen, 0) INTO v_margin 
        FROM margin_penjualan 
        WHERE `STATUS` = 1 
        ORDER BY idmargin_penjualan DESC LIMIT 1;
        RETURN ROUND(v_harga_dasar + (v_harga_dasar * (v_margin / 100)));
    ELSE
        RETURN v_harga_dasar;
    END IF;
END$$

DELIMITER ;

CREATE OR REPLACE VIEW vu_transaksi_pengadaan AS
SELECT 
    p.idpengadaan,
    p.`timestamp`,
    v.nama_vendor,
    u.username,
    p.subtotal_nilai,
    p.ppn,
    p.total_nilai,
    CASE p.`status`
        WHEN 'P' THEN 'Pending'
        WHEN 'S' THEN 'Selesai'
        WHEN 'B' THEN 'Batal'
        ELSE p.`status`
    END AS status_ket,
    p.`status` AS status_kode
FROM pengadaan p
JOIN vendor v ON p.vendor_idvendor = v.idvendor
JOIN `user` u ON p.user_iduser = u.iduser
ORDER BY p.idpengadaan DESC;

CREATE OR REPLACE VIEW vu_detail_pengadaan AS
SELECT 
    dp.iddetail_pengadaan,
    dp.idpengadaan,
    dp.idbarang,
    b.nama AS nama_barang,
    s.nama_satuan,
    dp.harga_satuan,
    dp.jumlah,
    dp.sub_total
FROM detail_pengadaan dp
JOIN barang b ON dp.idbarang = b.idbarang
JOIN satuan s ON b.idsatuan = s.idsatuan;

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_tambah_detail_pengadaan$$
CREATE PROCEDURE sp_tambah_detail_pengadaan(
    IN p_idpengadaan INT, 
    IN p_idbarang INT, 
    IN p_jumlah INT
)
BEGIN
    DECLARE v_harga INT DEFAULT fn_ambil_harga(p_idbarang, 'BELI');
    
    IF p_jumlah <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Jumlah pengadaan harus lebih dari 0!';
    ELSE
        INSERT INTO detail_pengadaan (harga_satuan, jumlah, sub_total, idbarang, idpengadaan)
        VALUES (v_harga, p_jumlah, (v_harga * p_jumlah), p_idbarang, p_idpengadaan);
    END IF;
END$$

DELIMITER ;

DELIMITER $$

DROP TRIGGER IF EXISTS trg_after_insert_detail_pengadaan$$
CREATE TRIGGER trg_after_insert_detail_pengadaan
AFTER INSERT ON detail_pengadaan
FOR EACH ROW
BEGIN
    DECLARE v_sub INT;
    
    SELECT COALESCE(SUM(sub_total), 0) INTO v_sub 
    FROM detail_pengadaan 
    WHERE idpengadaan = NEW.idpengadaan;
    
    UPDATE pengadaan 
    SET subtotal_nilai = v_sub,
        ppn = ROUND(v_sub * 0.11),
        total_nilai = v_sub + ROUND(v_sub * 0.11)
    WHERE idpengadaan = NEW.idpengadaan;
END$$

DROP TRIGGER IF EXISTS trg_after_delete_detail_pengadaan$$
CREATE TRIGGER trg_after_delete_detail_pengadaan
AFTER DELETE ON detail_pengadaan
FOR EACH ROW
BEGIN
    DECLARE v_sub INT;
    
    SELECT COALESCE(SUM(sub_total), 0) INTO v_sub 
    FROM detail_pengadaan 
    WHERE idpengadaan = OLD.idpengadaan;
    
    UPDATE pengadaan 
    SET subtotal_nilai = v_sub,
        ppn = ROUND(v_sub * 0.11),
        total_nilai = v_sub + ROUND(v_sub * 0.11)
    WHERE idpengadaan = OLD.idpengadaan;
END$$

DELIMITER ;