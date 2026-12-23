CREATE OR REPLACE VIEW vu_detail_penerimaan AS
SELECT 
    dpr.iddetail_penerimaan,
    dpr.idpenerimaan,
    dpr.barang_idbarang,
    b.nama AS nama_barang,
    s.nama_satuan,
    dpr.jumlah_terima,
    dpr.harga_satuan_terima,
    dpr.sub_total_terima
FROM detail_penerimaan dpr
JOIN barang b ON dpr.barang_idbarang = b.idbarang
JOIN satuan s ON b.idsatuan = s.idsatuan;

DELIMITER $$

DROP PROCEDURE IF EXISTS sp_tambah_detail_penerimaan$$
CREATE PROCEDURE sp_tambah_detail_penerimaan(
    IN p_idpenerimaan INT,
    IN p_idbarang INT,
    IN p_jumlah_terima INT,
    IN p_harga_terima INT
)
BEGIN
    DECLARE v_harga_final INT;
    
    IF p_jumlah_terima <= 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Jumlah barang diterima harus lebih dari 0!';
    ELSE
        -- Jika harga di form dikosongkan (0), ambil otomatis harga beli dari fn_ambil_harga
        IF p_harga_terima <= 0 THEN
            SET v_harga_final = fn_ambil_harga(p_idbarang, 'BELI');
        ELSE
            SET v_harga_final = p_harga_terima;
        END IF;

        INSERT INTO detail_penerimaan (idpenerimaan, barang_idbarang, jumlah_terima, harga_satuan_terima, sub_total_terima)
        VALUES (p_idpenerimaan, p_idbarang, p_jumlah_terima, v_harga_final, (v_harga_final * p_jumlah_terima));
    END IF;
END$$

DELIMITER ;

DELIMITER $$

DROP TRIGGER IF EXISTS trg_after_insert_detail_penerimaan$$
CREATE TRIGGER trg_after_insert_detail_penerimaan
AFTER INSERT ON detail_penerimaan
FOR EACH ROW
BEGIN
    DECLARE v_stok_lama INT;
    SET v_stok_lama = f_cek_stok(NEW.barang_idbarang);
    
    INSERT INTO kartu_stok (jenis_transaksi, masuk, keluar, stock, created_at, idtransaksi, idbarang)
    VALUES ('M', NEW.jumlah_terima, 0, (v_stok_lama + NEW.jumlah_terima), NOW(), NEW.idpenerimaan, NEW.barang_idbarang);
END$$

-- Bonus Trigger: Jika item detail penerimaan dihapus, kurangi kembali stok di kartu_stok
DROP TRIGGER IF EXISTS trg_after_delete_detail_penerimaan$$
CREATE TRIGGER trg_after_delete_detail_penerimaan
AFTER DELETE ON detail_penerimaan
FOR EACH ROW
BEGIN
    DECLARE v_stok_lama INT;
    SET v_stok_lama = f_cek_stok(OLD.barang_idbarang);
    
    INSERT INTO kartu_stok (jenis_transaksi, masuk, keluar, stock, created_at, idtransaksi, idbarang)
    VALUES ('K', 0, OLD.jumlah_terima, (v_stok_lama - OLD.jumlah_terima), NOW(), OLD.idpenerimaan, OLD.barang_idbarang);
END$$

DELIMITER ;

DELIMITER $$

DROP FUNCTION IF EXISTS fn_qty_sudah_diterima$$
CREATE FUNCTION fn_qty_sudah_diterima(p_idpengadaan INT, p_idbarang INT) 
RETURNS INT
DETERMINISTIC
BEGIN
    DECLARE v_total INT;
    SELECT COALESCE(SUM(dpr.jumlah_terima), 0) INTO v_total
    FROM detail_penerimaan dpr
    JOIN penerimaan pr ON dpr.idpenerimaan = pr.idpenerimaan
    WHERE pr.idpengadaan = p_idpengadaan AND dpr.barang_idbarang = p_idbarang;
    
    RETURN v_total;
END$$

DROP PROCEDURE IF EXISTS sp_opsi_barang_penerimaan$$
CREATE PROCEDURE sp_opsi_barang_penerimaan(IN p_idpenerimaan INT)
BEGIN
    SELECT 
        dp.idbarang,
        dp.nama_barang,
        dp.nama_satuan,
        dp.jumlah AS qty_pesan,
        dp.harga_satuan AS harga_po,
        fn_qty_sudah_diterima(dp.idpengadaan, dp.idbarang) AS sudah_diterima
    FROM vu_detail_pengadaan dp
    JOIN penerimaan pr ON dp.idpengadaan = pr.idpengadaan
    WHERE pr.idpenerimaan = p_idpenerimaan;
END$$

DELIMITER ;